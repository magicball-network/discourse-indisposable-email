# frozen_string_literal: true

RSpec.describe DiscourseIndisposableEmail::EmailAddressValidator do
  let(:validator) { described_class.new }

  it "returns the domain part of an email" do
    expect(validator.get_domain("foo@Example.Test")).to eq("example.test")
    expect(validator.get_domain("nothing")).to eq("")
    expect(validator.get_domain("")).to eq("")
    expect(validator.get_domain(nil)).to eq("")
  end

  it "returns failure on missing domain" do
    expect(validator.allowed_address?("nothing")).to eq(:failure)
    expect(validator.allowed_address?("")).to eq(:failure)
    expect(validator.allowed_address?(nil)).to eq(:failure)
  end

  it "returns the cached result" do
    Discourse.cache.write("DIE::allow.test", :allow)
    Discourse.cache.write("DIE::deny.test", :deny)

    expect(validator.allowed_address?("foo@allow.test")).to eq(:allow)
    expect(validator.allowed_address?("foo@deny.test")).to eq(:deny)
    expect(validator.allowed_address?("foo@failure.test")).to eq(:failure)
  end

  it "persists the cache on success" do
    allow(Discourse.cache).to receive(:write)

    cls =
      Class.new(described_class) do
        def retrieve_status(domain)
          :allow
        end
      end
    validator = cls.new

    result = validator.allowed_address?("foo@allow.test")
    expect(result).to eq(:allow)
    expect(Discourse.cache).to have_received(:write).with(
      "DIE::allow.test",
      :allow
    )
  end

  it "persists the cache on deny" do
    allow(Discourse.cache).to receive(:write)

    cls =
      Class.new(described_class) do
        def retrieve_status(domain)
          :deny
        end
      end
    validator = cls.new

    result = validator.allowed_address?("foo@deny.test")
    expect(result).to eq(:deny)
    expect(Discourse.cache).to have_received(:write).with(
      "DIE::deny.test",
      :deny
    )
  end

  it "persists the cache on bad_reputation" do
    allow(Discourse.cache).to receive(:write)

    cls =
      Class.new(described_class) do
        def retrieve_status(domain)
          :bad_reputation
        end
      end
    validator = cls.new

    result = validator.allowed_address?("foo@bad-reputation.test")
    expect(result).to eq(:bad_reputation)
    expect(Discourse.cache).to have_received(:write).with(
      "DIE::bad-reputation.test",
      :bad_reputation
    )
  end

  it "does not persists the cache on unsupported status" do
    allow(Discourse.cache).to receive(:write)

    cls =
      Class.new(described_class) do
        def retrieve_status(domain)
          :foo_bar_quux
        end
      end
    validator = cls.new

    result = validator.allowed_address?("foo@unknown.test")
    expect(result).to eq(:foo_bar_quux)
    expect(Discourse.cache).to_not have_received(:write)
  end

  it "updates the settings for a block domain" do
    SiteSetting.indisposable_email_update_blocked_domains = true

    cls =
      Class.new(described_class) do
        def retrieve_status(domain)
          :deny
        end
      end
    validator = cls.new

    result = validator.allowed_address?("foo@deny.test")
    expect(result).to eq(:deny)

    expect(SiteSetting.blocked_email_domains.split("|")).to include("deny.test")
  end

  it "does not update settings for bad reputation" do
    SiteSetting.indisposable_email_update_blocked_domains = true

    cls =
      Class.new(described_class) do
        def retrieve_status(domain)
          :bad_reputation
        end

        def validator_id
          # Needed for the config value
          "usercheck"
        end
      end
    validator = cls.new
    SiteSetting.indisposable_email_reject_bad_reputation =
      validator.validator_id

    result = validator.allowed_address?("foo@spammer.test")
    expect(result).to eq(:bad_reputation)

    expect(SiteSetting.blocked_email_domains.split("|")).not_to include(
      "spammer.test"
    )
  end
end
