# Copyright (C) 2013-2014  Kouhei Sutou <kou@clear-code.com>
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

module ChupaText
  class Error < StandardError
  end

  class DownloadError < Error
    attr_reader :uri
    attr_reader :reason
    def initialize(uri, reason)
      @uri = uri
      @reason = reason
      super("Download error: <#{uri}>: #{reason}")
    end
  end

  class EncryptedError < Error
    attr_reader :data
    def initialize(data)
      @data = data
      super("Encrypted data: <#{data.uri}>(#{data.mime_type})")
    end
  end

  class InvalidDataError < Error
    attr_reader :data, :detail
    def initialize(data, detail)
      @data = data
      @detail = detail
      super("Invalid data: <#{data.uri}>(#{data.mime_type}): <#{detail}>")
    end
  end

  class HTTPServerError < Error
    attr_reader :data, :detail, :url
    def initialize(data, detail, url)
      @data = data
      @detail = detail
      @url = url
      super("HTTP server error: <#{data.uri}>(#{data.mime_type}): " +
            "<#{url}>: <#{detail}>")
    end
  end

  class HTTPServerNetworkError < HTTPServerError
  end

  class UnknownEncodingError < Error
    attr_reader :data, :encoding
    def initialize(data, encoding)
      @data = data
      @encoding = encoding
      super("Unknown encoding data: <#{data.uri}>(#{data.mime_type}): <#{encoding}>")
    end
  end

  class TimeoutError < Error
    attr_reader :data, :timeout
    def initialize(data, timeout)
      @data = data
      @timeout = timeout
      super("Timeout error: <#{data.uri}>(#{data.mime_type}): <#{timeout}>")
    end
  end

  class ExternalCommandError < Error
    attr_reader :data, :detail, :command
    def initialize(data, detail, command)
      @data = data
      @detail = detail
      @command = command
      super("External command error: <#{data.uri}>(#{data.mime_type}): " +
            "<#{command}>: <#{detail}>")
    end
  end
end
