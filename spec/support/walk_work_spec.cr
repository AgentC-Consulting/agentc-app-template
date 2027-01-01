require "spec"
require "./walk_work"

private LIMIT = WalkWork::LIMIT
private NONE  = WalkWork.new(0_u32, 0_u32, 0_u8, 0_u64)

private def digest_with(cost : UInt8) : String
  "$2a$#{cost.to_s.rjust(2, '0')}$#{"." * 53}"
end

describe WalkWork do
  describe "#over" do
    it "accepts no work, one of each, and each number one below its limit" do
      NONE.over(LIMIT).should be_empty
      WalkWork.new(1_u32, 1_u32, 1_u8, 1_u64).over(LIMIT).should be_empty
      WalkWork.new(239_u32, 31_u32, 10_u8, 63_999_998_u64).over(LIMIT).should be_empty
    end

    context "at the boundary" do
      it "accepts each number at its limit" do
        WalkWork.new(240_u32, 32_u32, 11_u8, 63_999_999_u64).over(LIMIT).should be_empty
      end
    end

    context "just past the boundary" do
      it "names each number that is one above its limit, alone" do
        LIMIT.copy_with(requests: 241_u32).over(LIMIT).should eq(["241 requests, at most 240"])
        LIMIT.copy_with(sign_ins: 33_u32).over(LIMIT).should eq(["33 sign-ins, at most 32"])
        LIMIT.copy_with(password_cost: 12_u8).over(LIMIT).should eq(["password cost 12, at most 11"])
        LIMIT.copy_with(bytes: 64_000_000_u64).over(LIMIT).should eq(["64000000 allocated bytes, at most 63999999"])
      end

      it "fails the walk's own check for each number that is one above its limit" do
        {LIMIT.copy_with(requests: 241_u32), LIMIT.copy_with(sign_ins: 33_u32),
         LIMIT.copy_with(password_cost: 12_u8), LIMIT.copy_with(bytes: 64_000_000_u64)}.each do |work|
          expect_raises(Spec::AssertionFailed, "to be empty") { work.over(LIMIT).should be_empty }
        end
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
  end

  describe "#since" do
    start = WalkWork.new(100_u32, 10_u32, 11_u8, 1_000_u64)
    largest = WalkWork.new(UInt32::MAX, UInt32::MAX, 11_u8, UInt64::MAX)

    it "gives the difference of each number, up to the largest value of its type" do
      WalkWork.new(101_u32, 12_u32, 11_u8, 1_003_u64).since(start).should eq(WalkWork.new(1_u32, 2_u32, 11_u8, 3_u64))
      largest.since(NONE).should eq(largest)
    end

    context "at the boundary of two equal readings" do
      it "gives zero and keeps the password cost" do
        start.since(start).should eq(NONE.copy_with(password_cost: 11_u8))
        largest.since(largest).should eq(NONE.copy_with(password_cost: 11_u8))
      end
    end

    context "just past the boundary of two equal readings" do
      it "raises when any of the numbers went down by one" do
        {start.copy_with(requests: 99_u32), start.copy_with(sign_ins: 9_u32), start.copy_with(bytes: 999_u64)}.each do |lower|
          expect_raises(OverflowError, "Arithmetic overflow") { lower.since(start) }
        end
      end
    end
  end

  describe ".highest_password_cost" do
    it "takes the higher cost whichever account comes first" do
      { {4_u8, 5_u8}, {11_u8, 12_u8}, {30_u8, 31_u8} }.each do |lower, higher|
        WalkWork.highest_password_cost([digest_with(lower), digest_with(higher)]).should eq(higher)
        WalkWork.highest_password_cost([digest_with(higher), digest_with(lower)]).should eq(higher)
        WalkWork.highest_password_cost([digest_with(lower), digest_with(lower), digest_with(higher)]).should eq(higher)
      end
    end

    context "at the boundary of the costs that bcrypt allows" do
      it "reads a single account at the lowest cost, at ours and at the highest" do
        {4_u8, 11_u8, 31_u8}.each do |cost|
          WalkWork.highest_password_cost([digest_with(cost)]).should eq(cost)
        end
      end
    end

    context "just past the boundary of the costs that bcrypt allows" do
      it "refuses the cost below the lowest and the one above the highest, also beside a right one" do
        {3_u8, 32_u8}.each do |cost|
          expect_raises(Crypto::Bcrypt::Error, "Invalid cost") { WalkWork.highest_password_cost([digest_with(cost)]) }
          expect_raises(Crypto::Bcrypt::Error, "Invalid cost") { WalkWork.highest_password_cost([digest_with(11_u8), digest_with(cost)]) }
        end
      end

      it "refuses a text that is no bcrypt digest" do
        {"", "abcdef"}.each do |text|
          expect_raises(Crypto::Bcrypt::Error, "Invalid hash string") { WalkWork.highest_password_cost([text]) }
        end
      end

      it "refuses to judge no account at all" do
        expect_raises(Enumerable::EmptyError, "Empty enumerable") { WalkWork.highest_password_cost([] of String) }
      end
    end
  end

  describe ".measure" do
    it "gives the work of its block alone" do
      RequestHelper.count_request
      RequestHelper.count_sign_in
      work = WalkWork.measure(7_u8) do
        3.times { RequestHelper.count_request }
        2.times { RequestHelper.count_sign_in }
      end
      RequestHelper.count_request
      {work.requests, work.sign_ins, work.password_cost}.should eq({3_u32, 2_u32, 7_u8})
    end

    it "counts every allocated byte, also those that a garbage collection has freed" do
      collections = GC.prof_stats.gc_no
      work = WalkWork.measure(7_u8) do
        50.times { Bytes.new(1_000_000) }
        GC.collect
        50.times { Bytes.new(1_000_000) }
        GC.collect
      end
      (GC.prof_stats.gc_no - collections).should be >= 2
      (100_000_000_u64..101_000_000_u64).should contain(work.bytes)
    end

    context "at the boundary of an empty block" do
      it "gives no request, no sign-in and next to no bytes" do
        work = WalkWork.measure(11_u8) { }
        {work.requests, work.sign_ins, work.password_cost}.should eq({0_u32, 0_u32, 11_u8})
        work.bytes.should be < 100_000_u64
      end
    end

    context "just past the boundary of an empty block" do
      it "gives one request, or one sign-in" do
        one_request = WalkWork.measure(11_u8) { RequestHelper.count_request }
        one_sign_in = WalkWork.measure(11_u8) { RequestHelper.count_sign_in }
        {one_request.requests, one_request.sign_ins}.should eq({1_u32, 0_u32})
        {one_sign_in.requests, one_sign_in.sign_ins}.should eq({0_u32, 1_u32})
      end

      it "passes on an error of the block" do
        expect_raises(IO::Error, "the app is down") { WalkWork.measure(11_u8) { raise IO::Error.new("the app is down") } }
      end
    end
  end
end
