# Copyright (C) 2019  Kouhei Sutou <kou@clear-code.com>
#
# This library is free software; you can redistribute it and/or
# modify it under the terms of the GNU Lesser General Public
# License as published by the Free Software Foundation; either
# version 2.1 of the License, or (at your option) any later version.
#
# This library is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
# Lesser General Public License for more details.
#
# You should have received a copy of the GNU Lesser General Public
# License along with this library; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301  USA

require "net/http"
require "pp"
require "uri"

module ChupaText
  module Decomposers
    class HTTPServer < Decomposer
      include Loggable

      registry.register("http-server", self)

      @@default_url = nil
      class << self
        def default_url
          @@default_url
        end

        def default_url=(url)
          @@default_url = url
        end
      end

      def initialize(options)
        super
        @url = @options[:url]
        @url = URI(@url) if @url
      end

      def target?(data)
        return false if data.text_plain?
        @url or default_url
      end

      def target_score(data)
        if target?(data)
          -100
        else
          nil
        end
      end

      def decompose(data, &block)
        url = @url || default_url
        http = Net::HTTP.new(url.host, url.port)
        http.use_ssl = true if url.is_a?(URI::HTTPS)
        if data.timeout.is_a?(Numeric)
          timeout = data.timeout * 0.9
          http.open_timeout = timeout
          http.read_timeout = timeout
          http.write_timeout = timeout if http.respond_to?(:write_timeout=)
          http.continue_timeout = timeout
        end
        begin
          http.start do
            process_request(url, http, data, &block)
          end
        # Network errors may be worth retrying.
        # The errors to catch are based on net-http:
        # https://github.com/ruby/net-http/blob/v0.10.0/lib/net/http.rb#L1387-L1391
        rescue SystemCallError, IOError => error
          error do
            message = "#{log_tag}[connection] "
            message << "Failed to process data in server: "
            message << "#{url}: "
            message << "#{error.class}: #{error.message}\n"
            message << error.backtrace.join("\n")
            message
          end
          raise HTTPServerNetworkError.new(data,
                                           "#{error.class}: #{error.message}",
                                           url)
        rescue Timeout::Error => error
          error do
            message = "#{log_tag}[timeout] "
            message << "Failed to process data in server: "
            message << "#{url}: "
            message << "#{error.class}: #{error.message}\n"
            message << error.backtrace.join("\n")
            message
          end
          raise HTTPServerNetworkError.new(data,
                                           "#{error.class}: #{error.message}",
                                           url)
        end
      end

      private
      def default_url
        url = self.class.default_url || ENV["CHUPA_TEXT_HTTP_SERVER_URL"]
        return nil if url.nil?
        URI(url)
      end

      def process_request(url, http, data)
        request = Net::HTTP::Post.new(url)
        request["transfer-encoding"] = "chunked"
        request["expect"] = "100-continue" if http.continue_timeout
        data.open do |input|
          request.set_form(build_parameters(data, input),
                           "multipart/form-data")
          response = http.request(request)
          case response
          when Net::HTTPOK
            extracted = JSON.parse(response.body)
            (extracted["texts"] || []).each do |text|
              text_data = TextData.new(text["body"], source_data: data)
              text.each do |key, value|
                case key
                when "body", "mime-type", "size"
                  # They are already set by `TextData.new`.
                when "path", "uri"
                  # They are locations in the server.
                  # They're meaningless in the client.
                else
                  text_data[key] = value
                end
              end
              yield(text_data)
            end
          else
            error do
              message = "#{log_tag} Failed to process data in server: "
              message << "<#{data.uri}>(#{data.mime_type}): #{url}: "
              message << "#{response.code}: #{response.message.strip}\n"
              case response.content_type
              when "application/json"
                PP.pp(JSON.parse(response.body), message)
              else
                message << response.body
              end
              message
            end
            raise HTTPServerError.new(data,
                                      "#{response.code}: #{response.message.strip}",
                                      url)
          end
        end
      end

      def build_parameters(data, input)
        parameters = []
        [
          ["timeout",
           data.timeout || ChupaText::ExternalCommand.default_timeout],
          ["limit_cpu",
           data.limit_cpu || ChupaText::ExternalCommand.default_limit_cpu],
          ["limit_as",
           data.limit_as || ChupaText::ExternalCommand.default_limit_as],
          ["max_body_size", data.max_body_size],
          ["need_screenshot", data.need_screenshot?],
        ].each do |key, value|
          next if value.nil?
          parameters << [key, StringIO.new(value.to_s)]
        end
        parameters << [
          "data",
          input,
          {
            filename: data.path.to_s,
            content_type: data.mime_type,
          },
        ]
        parameters
      end

      def log_tag
        "[decomposer][http-server]"
      end
    end
  end
end
