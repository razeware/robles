# frozen_string_literal: true

# The login that `robles book|module|video secrets` uses to read a content repo's
# secrets from Secrets Manager (WEB-8322)
SECRETS_AWS_ACCESS_KEY_ID = ENV.fetch('SECRETS_AWS_ACCESS_KEY_ID', nil)
SECRETS_AWS_SECRET_ACCESS_KEY = ENV.fetch('SECRETS_AWS_SECRET_ACCESS_KEY', nil)
SECRETS_AWS_REGION = 'us-east-1'
