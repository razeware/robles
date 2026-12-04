# frozen_string_literal: true

require 'fileutils'
require 'tmpdir'
require_relative '../test_helper'

module Parser
  # A chapter's `ai_disclosure` can be written in its entry under `segments` in
  # publish.yaml instead of in its metadata block. Either way it reaches linting,
  # the publish guard and the payload alexandria receives in the same shape.
  # Written in both, it fails rather than robles picking one.
  class PublishYamlAiDisclosureTest < Minitest::Test
    BLOCK = { 'words' => 'author_written', 'code' => 'none' }.freeze

    def setup
      @root = Dir.mktmpdir
    end

    def teardown
      FileUtils.remove_entry(@root)
    end

    def write(path, content)
      File.join(@root, path).tap do |file|
        FileUtils.mkdir_p(File.dirname(file))
        File.write(file, content)
      end
    end

    # A post-policy book with one section and one chapter. `entry` is merged into
    # the chapter's segment entry, and `metadata` is YAML added to the chapter's
    # metadata block.
    def book(entry: {}, metadata: '', kind: 'chapter')
      write('sections/01.md', "```metadata\ntitle: \"Section One\"\n```\n\nPlaceholder text.\n")
      write('chapters/01.md', "```metadata\nnumber: \"1\"\ntitle: \"Chapter One\"\n#{metadata}```\n\nPlaceholder text.\n")
      segments = [{ 'kind' => 'section', 'path' => 'sections/01.md' }, { 'kind' => kind, 'path' => 'chapters/01.md' }.merge(entry)]
      @publish_file = write('publish.yaml', { 'sku' => 'test-book', 'title' => 'Test Book', 'released_at' => Date.new(2026, 11, 1),
                                              'segments' => segments }.to_yaml)
      commit
      Parser::Publish.new(file: @publish_file).parse
    end

    # Parsing records the git hash, so the book needs a commit
    def commit
      repo = Git.init(@root)
      repo.config_set('user.name', 'robles test')
      repo.config_set('user.email', 'robles-test@example.com')
      repo.add(all: true)
      repo.commit('Fixture')
    end

    def chapter_payload(subject)
      JSON.parse(Api::Alexandria::BookUploader.new(subject).send(:payload))['book']['sections'].first['chapters'].first
    end

    def disclosure_warnings(subject)
      Linting::AiDisclosureLinter.new(subject:, file: @publish_file).lint
    end

    def disclosure_failures(subject)
      Linting::Validations::Book.new(book: subject, file: @publish_file).lint.select { _1.message.include?('AI disclosure') }
    end

    def test_a_block_in_the_publish_yaml_entry_is_published_like_one_in_the_metadata_block
      subject = book(entry: { 'ai_disclosure' => BLOCK })
      payload = chapter_payload(subject)

      assert_equal 'author_written', payload['ai_words']
      assert_equal 'none', payload['ai_code']
      assert_empty disclosure_warnings(subject)
      assert_empty AiDisclosure.errors_for(subject)
    end

    def test_not_applicable_in_the_publish_yaml_entry_silences_the_warning_and_publishes_nothing
      subject = book(entry: { 'ai_disclosure' => 'not_applicable' })
      payload = chapter_payload(subject)

      assert_empty disclosure_warnings(subject)
      assert_empty AiDisclosure.errors_for(subject)
      %w[ai_words ai_code ai_media ai_code_meta].each { |key| assert_nil payload[key] }
    end

    def test_a_dedications_entry_can_carry_a_disclosure_too
      assert_equal 'author_written', chapter_payload(book(entry: { 'ai_disclosure' => BLOCK }, kind: 'dedications'))['ai_words']
    end

    def test_a_bad_block_in_the_publish_yaml_entry_fails_lint_and_the_publish_guard
      subject = book(entry: { 'ai_disclosure' => { 'words' => 'written_by_a_robot' } })

      assert_includes AiDisclosure.errors_for(subject).join, '"written_by_a_robot" is not a permitted value'
      assert_equal [@publish_file], disclosure_failures(subject).map(&:absolute_path)
    end

    def test_a_disclosure_in_both_places_fails_lint_and_the_publish_guard
      subject = book(entry: { 'ai_disclosure' => BLOCK }, metadata: "ai_disclosure:\n  words: author_written_ai_edited\n")
      messages = AiDisclosure.errors_for(subject)

      assert_equal 1, messages.length
      assert_includes messages.first, "is written both in the chapter's metadata block and in its publish.yaml entry"
      refute_empty disclosure_failures(subject)
    end

    def test_not_applicable_in_both_places_still_counts_as_twice
      subject = book(entry: { 'ai_disclosure' => 'not_applicable' }, metadata: "ai_disclosure: not_applicable\n")

      assert_equal 1, AiDisclosure.errors_for(subject).length
    end

    def test_a_disclosure_key_written_loose_in_the_entry_is_reported_rather_than_dropped
      subject = book(entry: { 'words' => 'author_written' })

      assert_includes AiDisclosure.errors_for(subject).join, 'nest it inside the `ai_disclosure` block'
    end

    def test_an_entry_without_a_disclosure_leaves_the_metadata_block_in_charge
      subject = book(metadata: "ai_disclosure:\n  words: author_written_ai_edited\n")

      assert_equal 'author_written_ai_edited', chapter_payload(subject)['ai_words']
      assert_empty AiDisclosure.errors_for(subject)
    end

    def test_a_chapter_with_no_disclosure_anywhere_still_gets_the_warning
      assert_match(/its entry in publish\.yaml/, disclosure_warnings(book).first.message)
    end
  end
end
