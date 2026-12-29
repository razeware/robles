source 'https://rubygems.org'

git_source(:github) { |repo_name| "https://github.com/#{repo_name}" }

# Stealing some bits from rails
gem 'activemodel', '< 9'
gem 'activesupport', '< 9'

# Autoloading explictly will use zeitwerk
gem 'zeitwerk', '~> 2.3'

# Building a CLI
gem 'cli-ui', '~> 2'
gem 'thor', '~> 1.0', '>= 1.0.1'

# Markdown processing
# 2.x replaced cmark-gfm with Rust/comrak. It had no musl build when robles was
# pinned below 1, but it has shipped x86_64-linux-musl and aarch64-linux-musl
# platform gems since 2.1.0, which is what the alpine image needs.
gem 'commonmarker', '~> 2.10'

# HTTP Client
gem 'faraday', '~> 2'
gem 'faraday-retry'

# Git Client
gem 'git'

# Image processing
gem 'mini_magick'

# AWS Access
gem 'aws-sdk-s3', '~> 1.64'
gem 'aws-sdk-secretsmanager', '~> 1'

# For multithreading image proceesing
gem 'concurrent-ruby', '~> 1.1'

# Interacting with github
gem 'octokit'

# Interface with libsodium
gem 'rbnacl'

# Sending notifications to slack
gem 'slack-notifier', '~> 2.3', '>= 2.3.2'

# Local previewing
gem 'puma'
gem 'rackup'
gem 'sass-embedded'
gem 'sinatra', '~> 4'

# Forcing build of this cos it still doesn't work
# https://github.com/sass-contrib/sass-embedded-host-ruby/issues/210
# https://github.com/protocolbuffers/protobuf/issues/16853
gem 'google-protobuf', force_ruby_platform: RUBY_PLATFORM.include?('linux-musl')

# Controlling Chrome to create snapshots
gem 'ferrum'

# Saving pablo as a static site
gem 'rack-test'

# Creating transcripts
# Note: This is waiting for support for bundler 3.4 and ruby 3.2 on upstream.
# https://github.com/dbalatero/levenshtein-ffi/pull/12
gem 'levenshtein-ffi', require: 'levenshtein', git: 'https://github.com/razeware/levenshtein-ffi.git'
gem 'webvtt-ruby', require: 'webvtt'

# No longer part of the standard library
# irb stopped being a default gem in Ruby 4.0. The CLI requires it at load time
# for the `console` commands, so without it here every `bin/robles` invocation
# dies with a LoadError.
gem 'irb'
gem 'ostruct'

# Named here because no other gem requires it since rdoc 8. Without it robles
# falls back to the older copy that ships with Ruby, which bundler-audit can't
# see, and which has known vulnerabilities.
gem 'psych', '>= 5.5.4'

group :development do
  # For integration with VSCode
  gem 'rubocop', '~> 1.0'
  gem 'solargraph', '~> 0.39'

  # Known-vulnerable gem check, run by PR CI (WEB-7739)
  gem 'bundler-audit', require: false

  # Auto-reloading when serving locally
  gem 'guard', '~> 2', '>= 2.16.2'
  gem 'guard-livereload'
  gem 'rack-livereload'
end
