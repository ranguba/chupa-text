# Copyright (C) 2026  Kouhei Sutou <kou@clear-code.com>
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

require "json"

class TestHashFormatter < Test::Unit::TestCase
  include Helper

  def setup
    @formatter = ChupaText::Formatters::Hash.new
  end

  def format(data, extracted_data)
    @formatter.format_start(data)
    extracted_data.each do |extracted_datum|
      @formatter.format_extracted(extracted_datum)
    end
    @formatter.format_finish(data)
  end

  def test_duplicate_header_attribute_key
    data = ChupaText::TextData.new("Hello")
    data.uri = URI.parse("http://example.com/hello.xls")
    extracted = ChupaText::TextData.new("Sheet1", source_data: data)
    extracted["name"] = "Sheet1"
    extracted["size"] = 6

    formatted = format(data, [extracted])
    assert_equal({
                   "mime-type" => "text/plain",
                   "uri" => URI.parse("http://example.com/hello.xls"),
                   "size" => 5,
                   "texts" => [
                     {
                       "mime-type" => "text/plain",
                       "uri" => URI.parse("http://example.com/hello.xls"),
                       "size" => 6,
                       "name" => "Sheet1",
                       "body" => "Sheet1",
                     },
                   ],
                 },
                 formatted)
    assert_nothing_raised do
      JSON.generate(formatted)
    end
  end
end
