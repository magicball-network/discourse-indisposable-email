# frozen_string_literal: true

RSpec.describe DiscourseIndisposableEmail::ValidationService do
  let(:tld_validator) do
    validator =
      instance_double(
        "DiscourseIndisposableEmail::EmailAddressValidator",
        allowed_address?: :deny,
        enabled?: true
      )
    allow(validator).to receive(:allowed_address?) { |email|
      /.*spam.*/.match?(email) ?
        :bad_reputation :
        /.*\.invalid/.match?(email) ?
          :failure :
          /.*\.test/.match?(email) ? :allow : :deny
    }
    validator
  end

  let(:disabled_validator) do
    instance_double(
      "DiscourseIndisposableEmail::EmailAddressValidator",
      enabled?: false
    )
  end

  before(:example) { SiteSetting.indisposable_email_enabled = true }

  it "will validate an email address" do
    described_class.validators = [disabled_validator, tld_validator]

    res = described_class.allowed?("foo@example.test")
    expect(res).to be(true)

    # :failure is accepted when there are no more validators
    res = described_class.allowed?("foo@example.invalid")
    expect(res).to be(true)

    res = described_class.allowed?("foo@example.disposable")
    expect(res).to be(false)

    # Only "allow" has a positive result; bad_reputation is also denied
    res = described_class.allowed?("foo@spammer.test")
    expect(res).to be(false)
  end

  it "none will pass" do
    described_class.validators = []

    res = described_class.allowed?("foo@anything")
    expect(res).to be(true)
  end
end
