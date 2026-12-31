# frozen_string_literal: true

require "uri"
require "net/http"

module DiscourseIndisposableEmail
  # API specification: https://docs.rocketverifier.com/api/verify
  class RocketverifierValidator < EmailAddressValidator
    def validator_id
      "rocketverifier"
    end

    def enabled?
      SiteSetting.indisposable_email_rocketverifier_key.present? && !backoff?
    end

    def retrieve_status(domain)
      uri = URI("https://api.rocketverifier.com/v1/verify")
      request = { email: "redacted-for-privacy@#{domain}" }
      headers = {
        "Authorization" =>
          "Bearer #{SiteSetting.indisposable_email_rocketverifier_key}",
        "User-Agent" => HTTP_USER_AGENT,
        "Content-Type" => "application/json"
      }

      response = Net::HTTP.post(uri, request.to_json, headers)
      unless response.code == "200"
        handle_failure(response)
        return :failure
      end

      json = JSON.parse(response.body)

      @backoff_until = Time.now + 1.second

      return :deny if json["sub_status"] == "disposable"
      if SiteSetting.indisposable_email_reject_bad_reputation &&
           json["sub_status"] == "blocked"
        return :bad_reputation
      end
      :allow
    rescue StandardError => error
      Rails.logger.warn(
        "Communication failure with usercheck. #{error.message}"
      )
      :failure
    end

    def handle_failure(response)
      super(response)

      if response.code == "429"
        json =
          JSON.parse(
            (response.body && response.body.present?) ? response.body : "{}"
          )
        @backoff_until =
          Time.now +
            (
              json["error"] & ["details"] & ["retry_after_seconds"] || 300
            ).to_i.seconds
      end
    end
  end
end
