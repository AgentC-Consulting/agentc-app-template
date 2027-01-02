require "../spec_helper"

describe PasswordHashing do
  describe ".cost_for" do
    it "keeps the full cost in every named environment except test" do
      PasswordHashing.cost_for("production").should eq(11_u8)
      PasswordHashing.cost_for("development").should eq(11_u8)
      PasswordHashing.cost_for("staging").should eq(11_u8)
    end

    it "returns both costs as the smallest unsigned type" do
      PasswordHashing.cost_for("test").should be_a(UInt8)
      PasswordHashing.cost_for("tes").should be_a(UInt8)
    end

    context "at the boundary" do
      it "uses the lowest cost for exactly test" do
        PasswordHashing.cost_for("test").should eq(4_u8)
      end
    end

    context "just past the boundary" do
      it "keeps the full cost for every name close to test" do
        ["", "Test", "test ", "testing", "tes"].each do |environment|
          PasswordHashing.cost_for(environment).should eq(11_u8)
        end
      end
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

    context "at the boundary" do
      it "hashes an empty password and one of 72 bytes, counted in bytes" do
        ["", "a" * 72, "é" * 36].each do |password|
          Crypto::Bcrypt::Password.new(PasswordHashing.digest(password)).verify(password).should be_true
        end
      end
    end

    context "just past the boundary" do
      it "refuses a password of 73 bytes, also when it has only 37 characters" do
        ["a" * 73, "é" * 36 + "a"].each do |password|
          error = expect_raises(Crypto::Bcrypt::Error) { PasswordHashing.digest(password) }
          error.message.should eq("Invalid password size")
        end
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
