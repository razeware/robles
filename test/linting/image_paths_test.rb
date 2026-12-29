# frozen_string_literal: true

require_relative '../test_helper'

require 'fileutils'
require 'tmpdir'

module Linting
  # WEB-8349. Publishing refuses an image that leads out of the repo, so linting
  # has to fail on it too, on the line the author needs to change.
  class ImagePathsTest < Minitest::Test
    include TestHelpers

    # Yields the book's directory. outside.png sits beside it, out of the repo.
    def with_book
      Dir.mktmpdir do |parent|
        dir = File.join(parent, 'book')
        FileUtils.cp_r(fixture_path('ai_disclosure_book'), dir)
        FileUtils.mkdir(File.join(dir, 'images'))
        File.write(File.join(parent, 'outside.png'), 'not in the repo')
        Annotation.root_directory = Pathname.new(dir)
        yield dir
      end
    end

    def lint_chapter(dir, image)
      file = File.join(dir, 'chapters/image.md')
      File.write(file, "# Chapter\n\n![width=50%](#{image})\n")
      Linting::Image::Chapter.lint(::Chapter.new(title: 'Images', markdown_file: file, root_path: dir))
    end

    def assert_refused(annotations, relative_path)
      assert_equal 1, annotations.length
      annotation = annotations.first

      assert_equal 'failure', annotation.annotation_level
      assert_equal ['chapters/image.md', 3], [annotation.path, annotation.start_line]
      assert_includes annotation.message, "(#{relative_path}) isn't a regular file inside this repo"
    end

    def test_a_relative_path_out_of_the_repo_fails
      with_book { |dir| assert_refused(lint_chapter(dir, '../../outside.png'), '../../outside.png') }
    end

    def test_a_symlink_out_of_the_repo_fails
      with_book do |dir|
        File.symlink('../../outside.png', File.join(dir, 'images/link.png'))

        assert_refused(lint_chapter(dir, '../images/link.png'), '../images/link.png')
      end
    end

    def test_a_directory_fails
      with_book do |dir|
        FileUtils.mkdir(File.join(dir, 'images/folder.png'))

        assert_refused(lint_chapter(dir, '../images/folder.png'), '../images/folder.png')
      end
    end

    def test_a_file_or_a_symlink_that_stays_inside_the_repo_is_fine
      with_book do |dir|
        File.write(File.join(dir, 'images/real.png'), 'in the repo')
        File.symlink('real.png', File.join(dir, 'images/link.png'))

        assert_empty lint_chapter(dir, '../images/real.png')
        assert_empty lint_chapter(dir, '../images/link.png')
      end
    end

    def test_a_missing_image_is_still_only_reported_as_missing
      with_book do |dir|
        assert_equal ['This file (../images/none.png) does not exist.'], lint_chapter(dir, '../images/none.png').map(&:message)
      end
    end

    def test_an_attached_image_out_of_the_repo_fails
      with_book do |dir|
        annotations = Linting::Image::Book.lint(::Book.new(root_path: dir, cover_image: '../outside.png', sections: []))

        assert_equal ['failure'], annotations.map(&:annotation_level)
        assert_includes annotations.first.message, "(../outside.png) isn't a regular file inside this repo"
      end
    end

    # The metadata of this module is otherwise clean, so the image is all that can object
    def test_linting_a_whole_module_fails
      Dir.mktmpdir do |parent|
        dir = File.join(parent, 'module')
        FileUtils.cp_r(fixture_path('repo_name_module'), dir)
        File.write(File.join(parent, 'outside.png'), 'not in the repo')
        File.write(File.join(dir, 'lessons/01/01-text.md'), "\n![width=50%](../../../outside.png)\n", mode: 'a')
        commit_everything(dir)
        output = ContentModuleLinter.new(file: File.join(dir, 'module.yaml')).lint(options: { 'silent' => true, 'without-version' => true })

        refute output.validated
        assert_equal([['lessons/01/01-text.md', 'Invalid image reference']], output.annotations.map { [_1.path, _1.title] })
      end
    end

    # Linting reads the repo's name from its remote, and parsing records its git hash
    def commit_everything(dir)
      repo = Git.init(dir)
      repo.remote_add('origin', 'git@github.com:kodecocodes/m3-devtest.git')
      repo.config_set('user.name', 'robles test')
      repo.config_set('user.email', 'robles-test@example.com')
      repo.add(all: true)
      repo.commit('Fixture')
    end
  end
end
