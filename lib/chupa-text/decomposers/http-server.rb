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
        @target_extensions = normalize_list_option(
          @options[:target_extensions] ||
          ENV["CHUPA_TEXT_HTTP_SERVER_TARGET_EXTENSIONS"],
          strip_dot: true
        )
        @target_mime_types = normalize_list_option(
          @options[:target_mime_types] ||
          ENV["CHUPA_TEXT_HTTP_SERVER_TARGET_MIME_TYPES"]
        )
        @raise_on_error = if @options.key?(:raise_on_error)
                            !!@options[:raise_on_error]
                          else
                            ENV["CHUPA_TEXT_HTTP_SERVER_RAISE_ON_ERROR"] == "true"
                          end
      end

      def target?(data)
        return false if data.text_plain?
        return false unless @url or default_url
        if @target_extensions or @target_mime_types
          ext = data.extension || extract_extension(data.path)
          ext_matched = (@target_extensions &&
                         ext &&
                         @target_extensions.include?(ext.downcase))
          mime_matched = (@target_mime_types &&
                          data.mime_type &&
                          @target_mime_types.include?(data.mime_type.downcase))
          return !!(ext_matched || mime_matched)
        end
        true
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
        rescue SystemCallError => error
          error do
            message = "#{log_tag}[connection] "
            message << "Failed to process data in server: "
            message << "#{url}: "
            message << "#{error.class}: #{error.message}\n"
            message << error.backtrace.join("\n")
            message
          end
          raise Error, "#{log_tag}[connection] #{url}: #{error.class}: #{error.message}" if @raise_on_error
        rescue Net::OpenTimeout, Net::ReadTimeout => error
          error do
            message = "#{log_tag}[timeout] "
            message << "Failed to process data in server: "
            message << "#{url}: "
            message << "#{error.class}: #{error.message}\n"
            message << error.backtrace.join("\n")
            message
          end
          raise Error, "#{log_tag}[timeout] #{url}: #{error.class}: #{error.message}" if @raise_on_error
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
                next if key == "body"
                text_data[key] = value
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
            if @raise_on_error && response.is_a?(Net::HTTPServerError)
              raise Error, "#{log_tag}[server-error] #{url}: #{response.code} #{response.message}"
            end
          end
        end
      end

      def normalize_list_option(raw, strip_dot: false)
        return nil if raw.nil?
        values = case raw
                 when Array
                   raw
                 else
                   raw.to_s.split(",")
                 end
        normalized = values.filter_map do |item|
          s = item.to_s.strip.downcase
          s = s.delete_prefix(".") if strip_dot
          s.empty? ? nil : s
        end
        normalized.empty? ? nil : normalized
      end

      def extract_extension(path)
        return nil if path.nil?
        ext = File.extname(path.to_s).delete_prefix(".").downcase
        ext.empty? ? nil : ext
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
