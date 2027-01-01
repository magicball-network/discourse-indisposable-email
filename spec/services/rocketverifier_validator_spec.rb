# frozen_string_literal: true

RSpec.describe DiscourseIndisposableEmail::RocketverifierValidator do
  let(:validator) { described_class.new }

  before(:example) do
    SiteSetting.indisposable_email_rocketverifier_key = "test"
  end

  it "is enabled" do
    expect(validator.enabled?).to be(true)
    SiteSetting.indisposable_email_rocketverifier_key = ""
    expect(validator.enabled?).to be(false)
  end

  it "resolves a disposable domain" do
    stub_request(:post, "https://api.rocketverifier.com/v1/verify").with(
      headers: {
        authorization: "Bearer test",
        "content-type": "application/json"
      },
      body: {
        email: "redacted-for-privacy@sandbox.rocketverifier.com"
      }
    ).to_return(status: 200, body: die_file_fixture("rocketverifier.json"))

    result = validator.retrieve_status("sandbox.rocketverifier.com")
    expect(result).to be(:deny)
  end

  it "backs off on too many requests" do
    stub_request(:post, "https://api.rocketverifier.com/v1/verify").to_return(
      status: 429
    )

    result = validator.retrieve_status("error429.test")
    expect(result).to be(:failure)
    expect(validator.enabled?).to be(false)
  end

  it "fails on a network failure" do
    stub_request(:post, "https://api.rocketverifier.com/v1/verify").to_return(
      status: 500
    )

    result = validator.retrieve_status("error500.test")
    expect(result).to be(:failure)
    expect(validator.enabled?).to be(true)
  end

  it "produces a failure on invalid json" do
    stub_request(:post, "https://api.rocketverifier.com/v1/verify").to_return(
      status: 200,
      body: "this is not json"
    )

    result = validator.retrieve_status("nojson.test")
    expect(result).to be(:failure)
  end

  it "backs off with the retry limit" do
    payload = <<-JSON
      {
        "error": {
          "code": "rate_limited",
          "message": "Rate limit exceeded. Please try again later.",
          "details": {
            "limit": 5,
            "reset_at": "2026-12-31T07:56:51+00:00",
            "retry_after_seconds": 50
          },
          "hint": ...",
          "doc_url": ...",
          "request_id": "..."
        }
      }
    JSON
    stub_request(:post, "https://api.rocketverifier.com/v1/verify").to_return(
      status: 429,
      body: payload
    )

    result = validator.retrieve_status("error429.test")
    expect(result).to be(:failure)
    expect(validator.backoff?).to be(true)
  end

  it "rejects bad reputation" do
    stub_request(:post, "https://api.rocketverifier.com/v1/verify").with(
      headers: {
        authorization: "Bearer test",
        "content-type": "application/json"
      },
      body: {
        email: "redacted-for-privacy@sandbox.rocketverifier.com"
      }
    ).to_return(
      status: 200,
      body: die_file_fixture("rocketverifier-badrep.json")
    )

    result = validator.retrieve_status("sandbox.rocketverifier.com")
    expect(result).to be(:allow)

    SiteSetting.indisposable_email_reject_bad_reputation =
      validator.validator_id
    result = validator.retrieve_status("sandbox.rocketverifier.com")
    expect(result).to be(:bad_reputation)
  end
end
