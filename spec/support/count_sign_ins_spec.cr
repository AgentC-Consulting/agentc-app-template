require "../controllers/spec_helper"

private REGULAR       = "email=test%40example.com&password=agentc-placeholder:regular"
private ADMIN         = "email=admin%40example.com&password=agentc-placeholder:admin"
private NOBODY        = "email=nobody%40example.com&password=abcdef"
private ONE_TRY       = SentRequests.new(1_u32, 1_u32)
private NO_TRY        = SentRequests.new(1_u32, 0_u32)
private TRY_WITH_PAGE = SentRequests.new(2_u32, 1_u32)

private def page_headers : HTTP::Headers
  HTTP::Headers{"Accept" => "text/html", "Host" => "localhost"}
end

# The answer of the real app, and what sending it has added to the counts.
private def answer_and_count(& : SessionVisitor -> HTTP::Client::Response) : {HTTP::Client::Response, SentRequests}
  before = RequestHelper.sent
  response = yield SessionVisitor.new
  {response, RequestHelper.sent - before}
end

private def status_and_count(& : SessionVisitor -> HTTP::Client::Response) : {Int32, SentRequests}
  response, count = answer_and_count { |visitor| yield visitor }
  {response.status_code, count}
end

describe CountSignIns do
  # collar: none, it takes the app as it is and has no number with a limit
  describe ".watch" do
    it "has put one counter in front of every pipeline of the app" do
      pipelines = Amber::Server.handler.pipeline
      pipelines.keys.sort.should eq([:api, :auth, :static, :web])
      pipelines.each do |name, pipes|
        {name, pipes.index(&.is_a?(CountSignIns)), pipes.count(&.is_a?(CountSignIns))}.should eq({name, 0, 1})
      end
    end
  end

  describe "#call" do
    it "counts one try at every address that Amber sends to the sign-in action" do
      TestHelpers.create_regular_user
      ["/login", "/login/", "/login.json", "/%6Cogin", "/login?next=%2Fprofile"].each do |address|
        response, count = answer_and_count(&.sign_in(REGULAR, address: address))
        accepted = response.headers["Location"]? == "/dashboard" || response.body == %({"redirect_url":"/dashboard"})
        {address, accepted, count}.should eq({address, true, TRY_WITH_PAGE})
      end
    end

    it "counts accepted and refused tries of both account types, as HTML and as JSON" do
      TestHelpers.create_regular_user
      TestHelpers.create_admin_user
      { {REGULAR, "/dashboard"}, {ADMIN, "/dashboard"}, {NOBODY, "/login"} }.each do |login, destination|
        page, page_count = answer_and_count(&.sign_in(login))
        {page.status_code, page.headers["Location"]?, page_count}.should eq({302, destination, TRY_WITH_PAGE})
        json, json_count = answer_and_count(&.sign_in(login, "application/json"))
        {json.status_code, json.body, json_count}.should eq({200, %({"redirect_url":"#{destination}"}), TRY_WITH_PAGE})
      end
    end

    it "counts the second sign-in of the same visitor" do
      TestHelpers.create_regular_user
      _, count = answer_and_count do |visitor|
        visitor.sign_in(REGULAR)
        visitor.sign_in(REGULAR)
      end
      count.should eq(SentRequests.new(4_u32, 2_u32))
    end

    it "counts a try that the app refuses for its missing token" do
      status_and_count(&.post("/login", page_headers, REGULAR)).should eq({403, ONE_TRY})
    end

    it "counts no try for a request that reaches another action or none" do
      status_and_count(&.get("/login", page_headers)).should eq({200, NO_TRY})
      status_and_count(&.get("/", page_headers)).should eq({200, NO_TRY})
      status_and_count(&.get("/logout", page_headers)).should eq({302, NO_TRY})
      ["/", "/logout", "/logins", "/login/new", "/Login"].each do |address|
        {address, status_and_count(&.post(address, page_headers, NOBODY))}.should eq({address, {405, NO_TRY}})
      end
    end

    it "follows the method that a form or a header puts in the place of POST" do
      status_and_count(&.sign_in("#{NOBODY}&_method=GET")).should eq({200, SentRequests.new(2_u32, 0_u32)})
      status_and_count(&.post("/login", page_headers, "_method=GET")).should eq({403, NO_TRY})
      status_and_count(&.post("/login", page_headers.merge!({"X-HTTP-Method-Override" => "GET"}), NOBODY)).should eq({403, NO_TRY})
      status_and_count(&.post("/login", page_headers, "_method=PATCH")).should eq({405, NO_TRY})
    end

    context "at the boundary of a parameter name" do
      it "counts a try with a name of 1,024 bytes, in the address and in the form" do
        name = "n" * 1_024
        status_and_count(&.sign_in(NOBODY, address: "/login?#{name}=1")).should eq({302, TRY_WITH_PAGE})
        status_and_count(&.sign_in("#{NOBODY}&#{name}=1")).should eq({302, TRY_WITH_PAGE})
      end
    end

    context "just past the boundary of a parameter name" do
      it "leaves the refusal of 1,025 bytes to Amber and counts the request alone" do
        name = "n" * 1_025
        status_and_count(&.post("/login?#{name}=1", page_headers, NOBODY)).should eq({400, NO_TRY})
        status_and_count(&.post("/login", page_headers, "#{NOBODY}&#{name}=1")).should eq({400, NO_TRY})
      end

      it "leaves the refusal of a compressed form to Amber and counts the request alone" do
        headers = page_headers.merge!({"Content-Encoding" => "gzip"})
        response, count = answer_and_count(&.post("/login", headers, NOBODY))
        response.success?.should be_false
        {response.status_code, count}.should eq({415, NO_TRY})
      end
    end
  end
end
