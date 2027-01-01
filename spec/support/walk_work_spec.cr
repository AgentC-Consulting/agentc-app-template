require "spec"
require "./walk_work"

private LIMIT = WalkWork::LIMIT
private NONE  = WalkWork.new(0_u32, 0_u32, 0_u8, 0_u64)

private def digest_with(cost : UInt8) : String
  "$2a$#{cost.to_s.rjust(2, '0')}$#{"." * 53}"
end

describe WalkWork do
  describe "#over" do
    it "accepts no work, one of each, and each number at its limit or one below" do
      NONE.over(LIMIT).should be_empty
      WalkWork.new(1_u32, 1_u32, 1_u8, 1_u64).over(LIMIT).should be_empty
      LIMIT.over(LIMIT).should be_empty
      WalkWork.new(239_u32, 31_u32, 10_u8, 63_999_998_u64).over(LIMIT).should be_empty
      WalkWork.new(240_u32, 32_u32, 11_u8, 63_999_999_u64).over(LIMIT).should be_empty
    end

    it "names each number that is one above its limit, alone" do
      LIMIT.copy_with(requests: 241_u32).over(LIMIT).should eq(["241 requests, at most 240"])
      LIMIT.copy_with(sign_ins: 33_u32).over(LIMIT).should eq(["33 sign-ins, at most 32"])
      LIMIT.copy_with(password_cost: 12_u8).over(LIMIT).should eq(["password cost 12, at most 11"])
      LIMIT.copy_with(bytes: 64_000_000_u64).over(LIMIT).should eq(["64000000 allocated bytes, at most 63999999"])
    end

    it "names all four at the largest value of each type" do
      WalkWork.new(UInt32::MAX, UInt32::MAX, UInt8::MAX, UInt64::MAX).over(LIMIT).should eq([
        "4294967295 requests, at most 240",
        "4294967295 sign-ins, at most 32",
        "password cost 255, at most 11",
        "18446744073709551615 allocated bytes, at most 63999999",
      ])
    end
  end

  describe "#since" do
    start = WalkWork.new(100_u32, 10_u32, 11_u8, 1_000_u64)
    largest = WalkWork.new(UInt32::MAX, UInt32::MAX, 11_u8, UInt64::MAX)

    it "gives zero for two equal snapshots and keeps the password cost" do
      start.since(start).should eq(NONE.copy_with(password_cost: 11_u8))
      largest.since(largest).should eq(NONE.copy_with(password_cost: 11_u8))
    end

    it "gives the difference of each number, from one up to the largest value of its type" do
      WalkWork.new(101_u32, 12_u32, 11_u8, 1_003_u64).since(start).should eq(WalkWork.new(1_u32, 2_u32, 11_u8, 3_u64))
      largest.since(NONE).should eq(largest)
    end

    it "raises when any of the numbers went down by one" do
      {start.copy_with(requests: 99_u32), start.copy_with(sign_ins: 9_u32), start.copy_with(bytes: 999_u64)}.each do |lower|
        expect_raises(OverflowError, "Arithmetic overflow") { lower.since(start) }
      end
    end
  end

  describe ".highest_password_cost" do
    it "takes the higher cost whichever account comes first, from the lowest cost to the highest" do
      { {11_u8, 11_u8}, {4_u8, 5_u8}, {11_u8, 12_u8}, {30_u8, 31_u8} }.each do |lower, higher|
        WalkWork.highest_password_cost([digest_with(lower), digest_with(higher)]).should eq(higher)
        WalkWork.highest_password_cost([digest_with(higher), digest_with(lower)]).should eq(higher)
      end
    end

    it "refuses to judge no account at all" do
      expect_raises(Enumerable::EmptyError) { WalkWork.highest_password_cost([] of String) }
    end
  end

  describe ".so_far" do
    it "reads the requests and the sign-ins where they are counted" do
      start = WalkWork.so_far(7_u8)
      RequestHelper.count(HTTP::Request.new("POST", "/login"))
      RequestHelper.count(HTTP::Request.new("GET", "/login"))
      work = WalkWork.so_far(7_u8).since(start)
      {work.requests, work.sign_ins, work.password_cost}.should eq({2_u32, 1_u32, 7_u8})
    end

    it "counts every allocated byte, also after the memory is free again" do
      start = WalkWork.so_far(7_u8)
      100.times { Bytes.new(1_000_000) }
      bytes = WalkWork.so_far(7_u8).since(start).bytes
      (100_000_000_u64..101_000_000_u64).should contain(bytes)
    end
  end
end
