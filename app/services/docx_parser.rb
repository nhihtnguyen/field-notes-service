require "zip"

# Parses a .docx file into a flat list of paragraphs with character offsets.
#
# raw_text is paragraphs joined by "\n\n" — offsets are stable character
# positions within that string, used by the provenance backstop in Phase 4.
class DocxParser
  ParseError            = Class.new(StandardError)
  PasswordProtectedError = Class.new(ParseError)
  EmptyDocumentError    = Class.new(ParseError)

  Result = Data.define(:raw_text, :paragraphs)

  def self.parse(path) = new(path).parse

  # Reconstructs the paragraph list from a stored raw_text string.
  # Inverse of the join("\n\n") in #parse — used by GenerateArticleJob so it
  # doesn't need to re-open the original file.
  def self.paragraphs_from_raw_text(raw_text)
    offset = 0
    raw_text.split("\n\n").each_with_index.map do |text, i|
      para = {
        id:           "n#{i + 1}",
        loc:          "¶ #{i + 1}",
        text:,
        offset_start: offset,
        offset_end:   offset + text.length - 1
      }
      offset += text.length + 2
      para
    end
  end

  def initialize(path)
    @path = path
  end

  def parse
    xml        = extract_document_xml
    paragraphs = build_paragraphs(xml)
    raise EmptyDocumentError, "No text could be extracted — the document may contain only images" if paragraphs.empty?

    raw_text = paragraphs.map { _1[:text] }.join("\n\n")
    Result.new(raw_text:, paragraphs:)
  end

  private

  def extract_document_xml
    Zip::File.open(@path) do |zip|
      entry = zip.find_entry("word/document.xml")
      raise ParseError, "Not a valid .docx file" unless entry

      entry.get_input_stream.read
    end
  rescue Zip::Error
    raise PasswordProtectedError, "The document couldn't be opened — it may be password-protected or corrupted"
  end

  # Extracts non-empty paragraphs from the document body (including table cells).
  # Each paragraph gets a stable id ("n1", "n2", …) and character offsets into raw_text.
  def build_paragraphs(xml)
    doc = Nokogiri::XML(xml)
    doc.remove_namespaces!

    texts = doc.xpath("//body//p")
               .map { |p| p.xpath(".//t").map(&:text).join.strip }
               .reject(&:empty?)

    offset = 0
    texts.each_with_index.map do |text, i|
      para = {
        id:           "n#{i + 1}",
        loc:          "¶ #{i + 1}",
        text:,
        offset_start: offset,
        offset_end:   offset + text.length - 1
      }
      offset += text.length + 2  # +2 for the "\n\n" separator in raw_text
      para
    end
  end
end
