# frozen_string_literal: true

module Parser
  # Parses a publish.yaml file, and returns a Book model object
  class Publish
    include Util::PathExtraction
    include Linting::FileExistenceChecker
    include Parser::ContentRoot

    VALID_BOOK_ATTRIBUTES = %i[sku edition title description_md released_at materials_url
                               cover_image email_mockup_image twitter_card_image artwork_image icon_image
                               trailer_video_url version_description professional difficulty
                               platform language editor domains categories who_is_this_for_md
                               covered_concepts_md hide_chapter_numbers in_flux forum_url
                               pages short_description recommended_skus isbn amazon_url deprecated
                               access_personal access_team].freeze

    attr_reader :book

    def parse
      load_book_segments
      load_vend_file
      apply_additonal_metadata
      update_authors_on_chapters
      book
    end

    def load_book_segments
      # `file` is already a full path. Only a manifest is relative to it.
      manifest_file = publish_file[:manifest_file]
      segment_file = content_file!(manifest_file ? apply_path(manifest_file) : file, kind: 'manifest', named_in: file)
      @book = Parser::BookSegments.new(file: segment_file, content_root:).parse
    end

    def load_vend_file
      book.assign_attributes(vend_file)
    end

    def apply_additonal_metadata
      book.assign_attributes(additional_attributes)
      book.root_path = root_directory
    end

    def update_authors_on_chapters
      book.sections.each do |section|
        section.chapters.each do |chapter|
          chapter.authors += authors
        end
      end
    end

    private

    def publish_file
      @publish_file ||= Psych.load_file(content_file!(file, kind: 'publish file', named_in: file), permitted_classes: [Date]).deep_symbolize_keys
    end

    def vend_file_path
      Pathname.new(file).dirname.join('vend.yaml').to_s
    end

    def authors
      @authors = Array.wrap(publish_file[:authors]).map do |author|
        Author.new(author)
      end
    end

    def vend_file
      @vend_file ||= file_exists?(vend_file_path) ? Parser::Vend.new(file: content_file!(vend_file_path, kind: 'vend file', named_in: file)).parse : {}
    end

    def additional_attributes
      @additional_attributes ||= publish_file.slice(*VALID_BOOK_ATTRIBUTES)
                                             .assert_valid_keys(*VALID_BOOK_ATTRIBUTES)
    end
  end
end
