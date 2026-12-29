# frozen_string_literal: true

module RepoManagement
  # The values for a content repo's GitHub Actions secrets, read from robles's own
  # secrets in AWS Secrets Manager (WEB-8322). cogsworth reads the same ones for new
  # module repos. Every value is checked before any is returned, and an error names
  # the secret and the key at fault, never a value.
  class StoredSecrets
    class Error < StandardError; end

    ENVIRONMENTS = %w[staging production].freeze
    SERVICE_TOKENS = { alexandria: 'ALEXANDRIA_API_V2_TOKEN', betamax: 'BETAMAX_API_V2_TOKEN' }.freeze
    SERVICE_TOKEN_PREFIX = 'kst_robles_'

    attr_reader :service

    # service is :alexandria for books and modules, :betamax for video courses
    def initialize(service:, client: nil)
      @service = service
      @client = client
    end

    def to_h
      ENVIRONMENTS.reduce(slack_secrets) { |secrets, environment| secrets.merge(environment_secrets(environment)) }
    end

    private

    def environment_secrets(environment)
      {
        "#{service}_service_api_token_#{environment}": service_token(environment),
        "aws_access_key_id_#{environment}": value(environment, 'AWS_ACCESS_KEY_ID'),
        "aws_secret_access_key_#{environment}": value(environment, 'AWS_SECRET_ACCESS_KEY')
      }
    end

    # A repo has one copy of each Slack value, so only the production secret holds them
    def slack_secrets
      { slack_bot_token: value('production', 'SLACK_BOT_TOKEN'), slack_webhook_url: value('production', 'SLACK_WEBHOOK_URL') }
    end

    def service_token(environment)
      key = SERVICE_TOKENS.fetch(service)
      value(environment, key).tap do |token|
        raise Error, "#{key} in #{secret_id(environment)} isn't robles's own token: it should start with #{SERVICE_TOKEN_PREFIX}" unless token.start_with?(SERVICE_TOKEN_PREFIX)
      end
    end

    def value(environment, key)
      stored(environment)[key].presence || raise(Error, "#{key} is missing from #{secret_id(environment)} in Secrets Manager")
    end

    def stored(environment)
      @stored ||= {}
      @stored[environment] ||= read(secret_id(environment))
    end

    # Neither error is passed on as the cause: JSON's quotes the text it couldn't parse
    def read(id)
      values = JSON.parse(client.get_secret_value(secret_id: id).secret_string)
      raise Error, "#{id} in Secrets Manager doesn't hold a set of keys and values" unless values.is_a?(Hash)

      values
    rescue JSON::ParserError
      raise Error, "#{id} in Secrets Manager isn't valid JSON", cause: nil
    rescue Aws::Errors::ServiceError => e
      raise Error, "Couldn't read #{id} from Secrets Manager (#{e.code}). Check SECRETS_AWS_ACCESS_KEY_ID and SECRETS_AWS_SECRET_ACCESS_KEY", cause: nil
    end

    def secret_id(environment)
      "#{environment}/web/robles"
    end

    # robles uses AWS_ACCESS_KEY_ID to upload images, so this login has its own variables
    def client
      @client ||= begin
        raise Error, 'Set SECRETS_AWS_ACCESS_KEY_ID and SECRETS_AWS_SECRET_ACCESS_KEY to read from Secrets Manager' if SECRETS_AWS_ACCESS_KEY_ID.blank? || SECRETS_AWS_SECRET_ACCESS_KEY.blank?

        Aws::SecretsManager::Client.new(region: SECRETS_AWS_REGION, access_key_id: SECRETS_AWS_ACCESS_KEY_ID, secret_access_key: SECRETS_AWS_SECRET_ACCESS_KEY)
      end
    end
  end
end
