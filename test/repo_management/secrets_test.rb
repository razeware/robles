# frozen_string_literal: true

require_relative '../test_helper'

# WEB-8322: `robles book|module|video secrets` reads a content repo's Actions secrets
# from Secrets Manager, and writes all of them or none
class RepoManagementSecretsTest < Minitest::Test
  # All made up
  SHARED = { 'AWS_ACCESS_KEY_ID' => 'key-id-%s', 'AWS_SECRET_ACCESS_KEY' => 'key-secret-%s', 'ALEXANDRIA_API_V2_TOKEN' => 'kst_robles_alexandria-%s', 'BETAMAX_API_V2_TOKEN' => 'kst_robles_betamax-%s' }.freeze
  SLACK = { 'SLACK_BOT_TOKEN' => 'slack-bot', 'SLACK_WEBHOOK_URL' => 'https://slack.test/hook' }.freeze

  # Records what it's asked to write, and gives out a real public key to encrypt with
  class FakeGithub
    attr_reader :written

    def initialize(private_key)
      @private_key = private_key
      @written = {}
    end

    def get_actions_public_key(_repo)
      { key: Base64.strict_encode64(@private_key.public_key.to_bytes), key_id: 'key-1' }
    end

    def create_or_update_actions_secret(repo, name, options)
      raise "wrong key id for #{name}" unless options[:key_id] == 'key-1'

      box = RbNaCl::Boxes::Sealed.from_private_key(@private_key)
      @written[[repo, name.to_s]] = box.decrypt(Base64.strict_decode64(options[:encrypted_value]))
    end
  end

  def setup
    @stored = {
      'staging/web/robles' => SHARED.transform_values { |value| format(value, 'staging') },
      'production/web/robles' => SHARED.transform_values { |value| format(value, 'production') }.merge(SLACK)
    }
    @reads = []
    @github = FakeGithub.new(RbNaCl::PrivateKey.generate)
  end

  %i[book content_module].each do |mode|
    define_method("test_#{mode}_writes_the_alexandria_tokens") do
      apply(mode)

      assert_equal expected_secrets('alexandria'), written
    end
  end

  def test_video_course_writes_the_betamax_tokens
    apply(:video_course)

    assert_equal expected_secrets('betamax'), written
  end

  def test_each_secret_is_read_once
    apply(:book)

    assert_equal @stored.keys.sort, @reads.sort
  end

  def test_a_missing_or_blank_key_names_the_secret_and_key_and_writes_nothing
    @stored['production/web/robles'].delete('SLACK_WEBHOOK_URL')
    assert_refused(:book, 'SLACK_WEBHOOK_URL', 'production/web/robles')

    @stored['production/web/robles'].merge!(SLACK)
    @stored['staging/web/robles']['AWS_SECRET_ACCESS_KEY'] = ''
    assert_refused(:video_course, 'AWS_SECRET_ACCESS_KEY', 'staging/web/robles')
  end

  def test_a_service_token_that_is_not_robles_own_is_refused
    @stored['staging/web/robles']['ALEXANDRIA_API_V2_TOKEN'] = 'kst_carolus_someone-elses'
    assert_refused(:book, 'ALEXANDRIA_API_V2_TOKEN', 'staging/web/robles', 'kst_robles_')

    @stored['production/web/robles']['BETAMAX_API_V2_TOKEN'] = 'the-old-shared-token'
    assert_refused(:video_course, 'BETAMAX_API_V2_TOKEN', 'production/web/robles', 'kst_robles_')
  end

  def test_a_refused_read_says_which_login_to_check
    @failure = 'AccessDeniedException'

    assert_refused(:book, 'AccessDeniedException', 'SECRETS_AWS_ACCESS_KEY_ID')
  end

  def test_a_secret_that_is_not_json_is_refused_without_quoting_it
    @raw = 'not-json-but-secret'
    error = assert_refused(:book, "isn't valid JSON")

    refute_includes error.full_message, @raw
  end

  def test_a_missing_login_is_refused_before_calling_aws
    error = assert_raises(RepoManagement::StoredSecrets::Error) { RepoManagement::StoredSecrets.new(service: :alexandria).to_h }

    assert_includes error.message, 'SECRETS_AWS_ACCESS_KEY_ID'
  end

  # The logger printed every request's headers, GITHUB_TOKEN included
  def test_github_requests_are_not_logged
    handlers = RepoManagement::Secrets.new(repo: 'kodecocodes/m3-devtest', mode: :book).middleware.handlers

    refute_includes handlers, Faraday::Response::Logger
  end

  private

  def apply(mode)
    secrets = RepoManagement::Secrets.new(repo: 'kodecocodes/m3-devtest', mode:, secrets_manager:)
    github = @github
    secrets.define_singleton_method(:client) { github }
    secrets.apply_secrets
  end

  def secrets_manager
    Aws::SecretsManager::Client.new(region: 'us-east-1', stub_responses: { get_secret_value: lambda { |context|
      id = context.params[:secret_id]
      @reads << id
      @failure || { secret_string: @raw || @stored.fetch(id).to_json }
    } })
  end

  def written
    @github.written.transform_keys do |repo, name|
      assert_equal 'kodecocodes/m3-devtest', repo
      name
    end
  end

  def expected_secrets(service)
    %w[staging production].each_with_object({ 'SLACK_BOT_TOKEN' => 'slack-bot', 'SLACK_WEBHOOK_URL' => 'https://slack.test/hook' }) do |environment, expected|
      expected["#{service.upcase}_SERVICE_API_TOKEN_#{environment.upcase}"] = "kst_robles_#{service}-#{environment}"
      expected["AWS_ACCESS_KEY_ID_#{environment.upcase}"] = "key-id-#{environment}"
      expected["AWS_SECRET_ACCESS_KEY_#{environment.upcase}"] = "key-secret-#{environment}"
    end
  end

  # The error names what's wrong, holds no value, and comes before anything is written
  def assert_refused(mode, *mentions)
    error = nil
    out, err = capture_io { error = assert_raises(RepoManagement::StoredSecrets::Error) { apply(mode) } }

    mentions.each { |mention| assert_includes error.message, mention }
    @stored.values.flat_map(&:values).compact_blank.each { |value| refute_includes [error.full_message, out, err].join, value }
    assert_empty @github.written
    error
  end
end
