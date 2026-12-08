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

require "archive/zip"
require "io/like"

module ChupaText
  module Unzippable
    private
    def unzip(data)
      data.open do |input|
        begin
          Archive::Zip.open(prepare_zip_input(input)) do |zip|
            yield(zip)
          end
        rescue Archive::Zip::Error => zip_error
          error do
            message = "#{log_tag} Failed to process zip: "
            message << "#{zip_error.class}: #{zip_error.message}\n"
            message << zip_error.backtrace.join("\n")
            message
          end
          raise InvalidDataError.new(data,
                                     "#{zip_error.class}: " +
                                     "#{zip_error.message}")
        end
      end
    end

    def prepare_zip_input(input)
      begin
        input.nonblock?
      rescue NotImplementedError
        # io-like 0.4.0 (used by archive-zip 0.13.0 or later) calls
        # IO#nonblock? unconditionally but it's not implemented on
        # Windows. Note that we can't use
        # input.respond_to?(:nonblock?) to detect it because it
        # returns false for not implemented methods.
        input.define_singleton_method(:nonblock?) do
          false
        end
      end
      input
    end

    # Returns an IO-compatible object to read the content of the
    # given ZIP entry.
    #
    # Archive::Zip::Entry#file_data returns a low-level reader. It
    # requires the length argument for #read, may return less data
    # than requested and raises EOFError at the end of the stream.
    # We wrap it with IO::Like to provide IO compatible behavior.
    #
    # We use autoclose: false because closing the wrapper closes the
    # underlying streams including the ZIP archive input itself.
    def open_entry(entry)
      IO::Like.new(entry.file_data, autoclose: false)
    end
  end
end
