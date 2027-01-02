require "../spec_helper"

describe PasswordHashing do
  describe ".cost_for" do
    it "keeps the full cost everywhere except in the test environment" do
      costs = ["production", "development", "staging", "Test", "test ", "testing", "", "test"].map do |environment|
        {environment, PasswordHashing.cost_for(environment)}
      end

      costs.should eq([
        {"production", 11}, {"development", 11}, {"staging", 11}, {"Test", 11},
        {"test ", 11}, {"testing", 11}, {"", 11}, {"test", 4},
      ])
    end
  end

  describe ".digest" do
    it "stores the environment's cost and verifies only the same password" do
      {"production" => "$2a$11$", "development" => "$2a$11$", "test" => "$2a$04$"}.each do |environment, prefix|
        digest = PasswordHashing.digest(TestHelpers::SIX_CHARACTERS, environment)

        digest.should start_with(prefix)
        stored = Crypto::Bcrypt::Password.new(digest)
        stored.verify(TestHelpers::SIX_CHARACTERS).should be_true
        stored.verify("abcdeg").should be_false
      end
    end
  end

  it "gives both user models the test cost in specs" do
    TestHelpers.create_regular_user.password_digest.should start_with("$2a$04$")
    TestHelpers.create_admin_user.password_digest.should start_with("$2a$04$")
  end

  it "signs in an account whose stored digest has the full cost" do
    user = TestHelpers.create_regular_user("full@example.com", TestHelpers::SIX_CHARACTERS)
    user.password = nil
    user.password_digest = PasswordHashing.digest(TestHelpers::SIX_CHARACTERS, "production")
    user.save!

    Users::Regular.authenticate("full@example.com", TestHelpers::SIX_CHARACTERS).should eq(user)
    Users::Regular.authenticate("full@example.com", "abcdeg").should be_nil
  end
end
