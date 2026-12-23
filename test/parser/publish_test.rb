# frozen_string_literal: true

require 'fileutils'
require 'tmpdir'
require_relative '../test_helper'

module Parser
  class PublishTest < Minitest::Test
    def in_book_repo(**metadata)
      Dir.mktmpdir do |dir|
        segments = [{ kind: 'section', path: 'section.md' }, { kind: 'chapter', path: 'chapter.md' }]
        publish = { sku: 'test-book', title: 'Test Book' }.merge(metadata)
        publish[:segments] = segments unless metadata.key?(:manifest_file)
        write(dir, 'publish.yaml', publish.deep_stringify_keys.to_yaml)
        write(dir, 'manifest.yaml', { title: 'Test Book', segments: }.deep_stringify_keys.to_yaml)
        write(dir, 'section.md', "```metadata\ntitle: Section One\n```\n")
        write(dir, 'chapter.md', "```metadata\ntitle: Chapter One\n```\n")
        commit(File.join(dir, 'book'))
        Dir.chdir(dir) { yield dir }
      end
    end

    def write(dir, name, content)
      FileUtils.mkdir_p(File.join(dir, 'book'))
      File.write(File.join(dir, 'book', name), content)
    end

    def commit(root)
      repo = Git.init(root)
      repo.config_set('user.name', 'robles test')
      repo.config_set('user.email', 'robles-test@example.com')
      repo.add(all: true)
      repo.commit('Fixture')
    end

    def chapter_titles(file)
      Publish.new(file:).parse.sections.flat_map(&:chapters).map(&:title)
    end

    def test_a_relative_publish_path_with_a_directory_part_parses
      in_book_repo { assert_equal ['Chapter One'], chapter_titles('book/publish.yaml') }
    end

    def test_a_relative_publish_path_still_finds_its_manifest_file
      in_book_repo(manifest_file: 'manifest.yaml') { assert_equal ['Chapter One'], chapter_titles('book/publish.yaml') }
    end

    def test_an_absolute_publish_path_still_parses
      in_book_repo { |dir| assert_equal ['Chapter One'], chapter_titles(File.join(dir, 'book/publish.yaml')) }
    end
  end
end
