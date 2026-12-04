# frozen_string_literal: true

module Parser
  # Parses the segments sections of the metadata file, and returns a Book model object
  class BookSegments
    include Util::PathExtraction
    include Util::GitHashable
    include Parser::ContentRoot

    VALID_SEGMENTS = %w[section chapter dedications team-bios].freeze

    # The directory holding publish.yaml. The manifest can sit below it.
    attr_reader :content_root

    def initialize(file:, content_root:)
      super(file:)
      @content_root = content_root
    end

    def parse
      sections = grouped_segments.map.with_index { |segments, idx| parse_section(segments, idx) }
      apply_auto_numbering(sections)
      Book.new(title: yaml[:title], sections:, git_commit_hash: git_hash)
    end

    def parse_section(segments, index)
      section_segment = segments.shift
      raise 'Invalid segment kind' unless section_segment[:kind] == 'section'

      chapters = segments.map.with_index { |segment, idx| parse_chapter(segment, idx) }
      markdown_file = content_file!(apply_path(section_segment[:path]), kind: 'section', named_in: file)
      Section.new(markdown_file:, ordinal: index, chapters:, root_path: Pathname.new(markdown_file).dirname.to_s).tap do |section|
        SectionMetadata.new(section).apply!
      end
    end

    def parse_chapter(segment, index)
      raise 'Invalid segment kind' unless %w[chapter dedications team-bios].include?(segment[:kind])

      markdown_file = content_file!(apply_path(segment[:path]), kind: 'chapter', named_in: file)
      Chapter.new(markdown_file:, ordinal: index, root_path: Pathname.new(markdown_file).dirname.to_s, kind: segment[:kind]).tap do |chapter|
        ChapterMetadata.new(chapter).apply!
        apply_segment_disclosure(chapter, segment)
      end
    end

    # A chapter's `ai_disclosure` can be written in its entry here instead of in
    # its metadata block, so front matter can be marked `not_applicable` beside
    # the book's structure. Written in both, the chapter fails lint and publish
    # rather than robles picking one. Disclosure keys written loose in the entry
    # are reported, as they are in a metadata block, rather than dropped.
    def apply_segment_disclosure(chapter, segment)
      chapter.ai_disclosure_misplaced_keys =
        Array.wrap(chapter.ai_disclosure_misplaced_keys) | ::AiDisclosure.misplaced_keys_in(segment)

      disclosure = segment[::AiDisclosure::BLOCK_KEY]
      return if disclosure.nil?

      if chapter.ai_disclosure.nil?
        chapter.ai_disclosure = disclosure
      else
        chapter.ai_disclosure_also_in = File.basename(file)
      end
    end

    private

    def yaml
      @yaml ||= Psych.load_file(file, permitted_classes: [Date]).deep_symbolize_keys
    end

    def grouped_segments
      yaml[:segments].filter { |segment| VALID_SEGMENTS.include?(segment[:kind]) }
                     .slice_before { |segment| segment[:kind] == 'section' }
                     .filter { |group| group.first[:kind] == 'section' }
    end

    def apply_auto_numbering(sections)
      section_index = 0
      chapter_index = 0
      sections.each do |section|
        section_index = section.auto_number(section_index)
        section.chapters.each do |chapter|
          chapter_index = chapter.auto_number(chapter_index)
        end
      end
    end
  end
end
