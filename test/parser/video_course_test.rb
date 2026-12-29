# frozen_string_literal: true

require 'tmpdir'
require_relative '../test_helper'

module Parser
  class VideoCourseTest < Minitest::Test
    # Each read of release.yaml also spawns a `git log`
    def test_the_release_file_and_git_hash_are_read_once
      Dir.mktmpdir do |dir|
        file = File.join(dir, 'release.yaml')
        File.write(file, { 'shortcode' => 'test-course', 'title' => 'Test Course', 'parts' => [] }.to_yaml)
        parser = VideoCourse.new(file:)
        calls = 0
        parser.define_singleton_method(:git_hash) { "hash-#{calls += 1}" }

        assert_equal 'hash-1', parser.parse.git_commit_hash
        assert_equal 'hash-1', parser.metadata[:git_commit_hash]
        assert_equal 1, calls
      end
    end
  end
end
