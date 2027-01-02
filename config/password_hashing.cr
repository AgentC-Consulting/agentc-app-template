require "crypto/bcrypt/password"

# Hashes passwords for every user model.
#
# Each increase of one in BCrypt's cost doubles the work of a guess. Specs sign
# people in hundreds of times, so they use the lowest cost BCrypt allows. Every
# other environment, named or misspelled, uses the full cost.
module PasswordHashing
  # BCrypt's own default.
  FULL_COST = Crypto::Bcrypt::DEFAULT_COST.to_u8

  # The lowest cost BCrypt accepts.
  TEST_COST = Crypto::Bcrypt::COST_RANGE.begin.to_u8

  # Returns the cost for *environment*; only exactly `"test"` is cheap.
  def self.cost_for(environment : String) : UInt8
    environment == "test" ? TEST_COST : FULL_COST
  end

  # Returns the digest to store for *password*. It carries its own cost, so
  # digests of both strengths verify in every environment. BCrypt takes up to
  # 72 bytes and raises `Crypto::Bcrypt::Error` for more.
  def self.digest(password : String, environment : String = APP_ENV) : String
    Crypto::Bcrypt::Password.create(password, cost_for(environment).to_i32).to_s
  end
end
