require "crypto/bcrypt/password"
require "../request_helper"

# What a walk through the app costs, counted by its own work. A busy computer
# changes the seconds and leaves these four numbers as they are.
record WalkWork, requests : UInt32, sign_ins : UInt32, password_cost : UInt8, bytes : UInt64 do
  # Everything this process has sent and allocated until now.
  def self.so_far(password_cost : UInt8) : WalkWork
    sent = RequestHelper.sent
    new(sent.requests, sent.sign_ins, password_cost, GC.stats.total_bytes)
  end

  # The work of the block alone: read before it, and again after it.
  def self.measure(password_cost : UInt8, & : ->) : WalkWork
    start = so_far(password_cost)
    yield
    finish = so_far(password_cost)
    finish.since(start)
  end

  # The most expensive check among the accounts that sign in.
  def self.highest_password_cost(digests : Array(String)) : UInt8
    digests.max_of { |digest| Crypto::Bcrypt::Password.new(digest).cost }.to_u8
  end

  # The work after *start*. A counter that went down raises OverflowError.
  def since(start : WalkWork) : WalkWork
    WalkWork.new(requests - start.requests, sign_ins - start.sign_ins, password_cost, bytes - start.bytes)
  end

  # Names each number that is above its limit.
  def over(limit : WalkWork) : Array(String)
    over = [] of String
    over << "#{requests} requests, at most #{limit.requests}" if requests > limit.requests
    over << "#{sign_ins} sign-ins, at most #{limit.sign_ins}" if sign_ins > limit.sign_ins
    over << "password cost #{password_cost}, at most #{limit.password_cost}" if password_cost > limit.password_cost
    over << "#{bytes} allocated bytes, at most #{limit.bytes}" if bytes > limit.bytes
    over
  end

  # Measured on two ten-core Mac minis at a load of 8 to 19: nine runs took 21 to 27
  # seconds, and each sent 215 requests with 28 sign-ins, at password cost 11, and
  # allocated 20.2 MB. One sign-in more per role stays within these limits; one
  # more per move or per sign-in does not. A password cost of 12 doubles the
  # rounds of each password check. The bytes stay below 64,000,000.
  LIMIT = new(requests: 240_u32, sign_ins: 32_u32, password_cost: 11_u8, bytes: 63_999_999_u64)
end
