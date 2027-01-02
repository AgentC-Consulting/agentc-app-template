require "crypto/bcrypt/password"

# Hashes passwords for every user model.
#
# The cost is a power of two: each step up doubles the work of a guess. Specs
# sign people in hundreds of times, so they use the lowest cost BCrypt allows.
# Every other environment, named or misspelled, uses the full cost.
module PasswordHashing
  # BCrypt's own default. Int32 is the type BCrypt takes.
  FULL_COST = Crypto::Bcrypt::DEFAULT_COST

  # The lowest cost BCrypt accepts.
  TEST_COST = Crypto::Bcrypt::COST_RANGE.begin

  # Returns the cost for *environment*; only exactly `"test"` is cheap.
  def self.cost_for(environment : String) : Int32
    environment == "test" ? TEST_COST : FULL_COST
  end

  # Returns the digest to store for *password*. It carries its own cost, so
  # digests of both strengths verify in every environment.
  def self.digest(password : String, environment : String = APP_ENV) : String
    Crypto::Bcrypt::Password.create(password, cost_for(environment)).to_s
  end
end
