# frozen_string_literal: true

module RepoManagement
  # Set secrets for GitHub Actions on a specified repo
  class Secrets
    attr_reader :repo, :mode

    def initialize(repo:, mode:, secrets_manager: nil)
      @repo = repo
      @mode = mode
      @secrets_manager = secrets_manager
    end

    # Raises before anything is written if a value is missing or wrong
    def secrets
      @secrets ||= StoredSecrets.new(service: mode == :video_course ? :betamax : :alexandria, client: @secrets_manager).to_h
    end

    # Every value is encrypted before the first is written, so a repo is never left half set up
    def apply_secrets
      secrets.transform_values { |value| options_for_secret(value) }
             .each { |name, options| client.create_or_update_actions_secret(repo, name.upcase, options) }
    end

    def options_for_secret(value)
      box = RbNaCl::Boxes::Sealed.from_public_key(key)
      encrypted_secret = box.encrypt(value)

      {
        encrypted_value: Base64.strict_encode64(encrypted_secret),
        key_id: public_key[:key_id]
      }
    end

    def key
      @key ||= begin
        decoded = Base64.decode64(public_key[:key])
        RbNaCl::PublicKey.new(decoded)
      end
    end

    def public_key
      @public_key ||= client.get_actions_public_key(repo)
    end

    def client
      @client ||= begin
        Octokit.middleware = middleware
        Octokit::Client.new(access_token: GITHUB_TOKEN)
      end
    end

    def middleware
      @middleware ||= Faraday::RackBuilder.new do |builder|
        builder.use Octokit::Middleware::FollowRedirects
        builder.use Octokit::Response::RaiseError
        builder.use Octokit::Response::FeedParser
        builder.adapter Faraday.default_adapter
      end
    end
  end
end
