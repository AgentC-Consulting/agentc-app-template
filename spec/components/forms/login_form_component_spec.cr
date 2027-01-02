require "../component_spec_helper"
require "../../../src/views/components/forms/login_form_component"

# Replays each short prefix on a pristine component so that undoing a field
# edit cannot leave error messages on an untouched form in another branch.
private class LoginWalk
  alias Form = Components::Forms::LoginFormComponent
  EMAILS = {
    ""                         => "Email is required",
    "invalid-email"            => "Invalid email format",
    "user@"                    => "Invalid email format",
    "a@b.c"                    => nil,
    "reader+tag@example.co.uk" => nil,
  }
  PASSWORDS = {
    ""        => "Password is required",
    "12345"   => "Password must be at least 6 characters",
    "123456"  => nil,
    "1234567" => nil,
  }
  @steps = [] of Proc(Form, Nil)
  getter cases = 0_u16

  # Explores every edit, submit and return to idle up to four steps.
  def walk(email : String = "", password : String = "", submitting : Bool = false, edited : Bool = false) : Nil
    return if @steps.size == 4
    EMAILS.each_key do |typed|
      @steps << ->(form : Form) { form.email = typed; nil }
      check(typed, password, submitting, true)
      @steps.pop
    end
    PASSWORDS.each_key do |typed|
      @steps << ->(form : Form) { form.password = typed; nil }
      check(email, typed, submitting, true)
      @steps.pop
    end
    {true, false}.each do |busy|
      @steps << ->(form : Form) { form.submitting = busy; nil }
      check(email, password, busy, edited)
      @steps.pop
    end
  end

  private def check(email : String, password : String, submitting : Bool, edited : Bool) : Nil
    form = Form.new(csrf_token: "token")
    @steps.each(&.call(form))
    result = AccessRules.validate_login(email, password)
    errors = form.validate
    unless result.email_error == EMAILS[email] && errors["email"]?.try(&.as_s?) == EMAILS[email]
      fail %(Rule failed: "the form requires an email with a domain" for #{email.inspect})
    end
    unless result.password_error == PASSWORDS[password] && errors["password"]?.try(&.as_s?) == PASSWORDS[password]
      fail %(Rule failed: "the form requires at least six password characters" for length #{password.size})
    end
    unless form.valid? == result.valid? && form.valid? == errors.empty?
      fail %(Rule failed: "#{AccessRules::RULE_FORM_VALIDATION}")
    end
    form.get_state("email").try(&.as_s?).should eq(email)
    form.get_state("password").try(&.as_s?).should eq(password)
    form.get_state("submitting").try(&.as_bool?).should eq(submitting)
    form.get_state("errors").try(&.as_h?).should eq(errors) if edited
    html = form.render
    html.should contain(submitting ? %(data-state="submitting") : %(data-state="idle"))
    errors.each_value { |message| html.should contain(message.as_s) } if edited
    @cases += 1_u16
    walk(email, password, submitting, edited)
  end
end

describe Components::Forms::LoginFormComponent do
  describe "initialization" do
    it "initializes with empty state" do
      form = Components::Forms::LoginFormComponent.new(csrf_token: "test-token")

      form.get_state("email").try(&.as_s?).should eq("")
      form.get_state("password").try(&.as_s?).should eq("")
      form.get_state("submitting").try(&.as_bool?).should be_false
    end

    it "initializes with pre-filled email" do
      form = Components::Forms::LoginFormComponent.new(
        csrf_token: "test-token",
        email_value: "user@example.com"
      )

      form.get_state("email").try(&.as_s?).should eq("user@example.com")
    end

    it "initializes with error message" do
      form = Components::Forms::LoginFormComponent.new(
        csrf_token: "test-token",
        error_message: "Invalid credentials"
      )

      form.get_state("error_message").try(&.as_s?).should eq("Invalid credentials")
    end
  end

  describe "#render_content" do
    it "renders login form" do
      form = Components::Forms::LoginFormComponent.new(csrf_token: "test-token")
      rendered = form.render

      rendered.should contain("Sign in to your account")
      rendered.should contain("Email address")
      rendered.should contain("Password")
      rendered.should contain("Sign in")
    end

    it "includes CSRF token" do
      form = Components::Forms::LoginFormComponent.new(csrf_token: "abc123")
      rendered = form.render

      rendered.should contain("name=\"_csrf\"")
      rendered.should contain("value=\"abc123\"")
    end

    it "includes Stimulus controller" do
      form = Components::Forms::LoginFormComponent.new(csrf_token: "test-token")
      rendered = form.render

      rendered.should contain("data-controller=\"login\"")
      rendered.should contain("data-action=\"submit->login#handleSubmit pageshow@window->login#handleReturn\"")
      rendered.should match(/role="alert"[^>]*><p data-login-target="refused"[^>]* hidden>[^<]*<a href="\/login"/)
      rendered.should match(/<p data-login-target="failed"[^>]* hidden>/)
    end

    it "pre-fills email when provided" do
      form = Components::Forms::LoginFormComponent.new(
        csrf_token: "test-token",
        email_value: "test@example.com"
      )
      rendered = form.render

      rendered.should contain("value=\"test@example.com\"")
    end

    it "displays error message from server" do
      form = Components::Forms::LoginFormComponent.new(
        csrf_token: "test-token",
        error_message: "Invalid email or password"
      )
      rendered = form.render

      rendered.should contain("Invalid email or password")
      rendered.should contain("bg-red-50")
    end

    it "does not display error when no message" do
      form = Components::Forms::LoginFormComponent.new(csrf_token: "test-token")
      rendered = form.render

      rendered.should_not contain("bg-red-50")
    end

    it "renders remember me checkbox" do
      form = Components::Forms::LoginFormComponent.new(csrf_token: "test-token")
      rendered = form.render

      rendered.should contain("remember-me")
      rendered.should contain("Remember me")
    end

    it "renders forgot password link" do
      form = Components::Forms::LoginFormComponent.new(csrf_token: "test-token")
      rendered = form.render

      rendered.should contain("Forgot your password?")
    end

    it "renders sign up link" do
      form = Components::Forms::LoginFormComponent.new(csrf_token: "test-token")
      rendered = form.render

      rendered.should contain("Don't have an account?")
      rendered.should contain("Sign up here")
    end

    it "shows submitting state" do
      form = Components::Forms::LoginFormComponent.new(csrf_token: "test-token")
      form.submitting = true
      rendered = form.render

      rendered.should contain("Signing in...")
      rendered.should contain("disabled")
    end

    context "at the boundary" do
      it "renders a valid pre-filled email inside the value attribute" do
        form = Components::Forms::LoginFormComponent.new(
          csrf_token: "test-token",
          email_value: "a@b.co"
        )
        form.render.should contain(%(value="a@b.co"))
      end
    end

    context "just past the boundary" do
      it "escapes quotes and markup in email so attributes cannot break out" do
        payload = %(a" autofocus onfocus="x<y@example.com)
        from_init = Components::Forms::LoginFormComponent.new(
          csrf_token: "test-token",
          email_value: payload
        )
        rendered_init = from_init.render
        rendered_init.should_not contain(%(value="a" autofocus))
        rendered_init.should contain(%(value="a&quot; autofocus onfocus=&quot;x&lt;y@example.com"))

        neighbor = %(a&b<c>"@example.com)
        from_setter = Components::Forms::LoginFormComponent.new(csrf_token: "test-token")
        from_setter.email = neighbor
        rendered_setter = from_setter.render
        rendered_setter.should_not contain(%(value="a&b<c>"))
        rendered_setter.should contain(%(value="a&amp;b&lt;c&gt;&quot;@example.com"))
      end
    end
  end

  describe "#validate" do
    it "validates empty email" do
      form = Components::Forms::LoginFormComponent.new(csrf_token: "test-token")
      form.email = ""

      form.valid?.should be_false
      errors = form.validate
      errors.has_key?("email").should be_true
      errors["email"].as_s.should eq("Email is required")
    end

    it "validates invalid email format" do
      form = Components::Forms::LoginFormComponent.new(csrf_token: "test-token")
      form.email = "invalid-email"

      form.valid?.should be_false
      errors = form.validate
      errors.has_key?("email").should be_true
      errors["email"].as_s.should eq("Invalid email format")
    end

    it "validates empty password" do
      form = Components::Forms::LoginFormComponent.new(csrf_token: "test-token")
      form.email = "user@example.com"
      form.password = ""

      form.valid?.should be_false
      errors = form.validate
      errors.has_key?("password").should be_true
      errors["password"].as_s.should eq("Password is required")
    end

    it "validates short password" do
      form = Components::Forms::LoginFormComponent.new(csrf_token: "test-token")
      form.email = "user@example.com"
      form.password = "12345"

      form.valid?.should be_false
      errors = form.validate
      errors.has_key?("password").should be_true
      errors["password"].as_s.should eq("Password must be at least 6 characters")
    end

    it "validates valid credentials" do
      form = Components::Forms::LoginFormComponent.new(csrf_token: "test-token")
      form.email = "user@example.com"
      form.password = "agentc-placeholder:login"

      form.valid?.should be_true
      form.validate.should be_empty
    end

    it "displays email validation errors" do
      form = Components::Forms::LoginFormComponent.new(csrf_token: "test-token")
      form.email = "invalid"
      rendered = form.render

      rendered.should contain("Invalid email format")
      rendered.should contain("text-red-600")
      rendered.should contain("border-red-300")
    end

    it "displays password validation errors" do
      form = Components::Forms::LoginFormComponent.new(csrf_token: "test-token")
      form.email = "user@example.com"
      form.password = "123"
      rendered = form.render

      rendered.should contain("Password must be at least 6 characters")
      rendered.should contain("text-red-600")
    end

    context "at the boundary" do
      it "checks every ordered edit and submission through four steps" do
        started_at = Time.instant
        proof = LoginWalk.new
        proof.walk
        proof.cases.should eq(16_104)
        STDERR.printf("  [proof:LoginForm] %d cases in %.4fs\n", proof.cases, (Time.instant - started_at).total_seconds)
      end
    end

    context "just past the boundary" do
      it "reports field errors when both email and five-character password fail" do
        form = Components::Forms::LoginFormComponent.new(csrf_token: "token")
        form.email = "@b.co"
        form.password = "12345"
        form.valid?.should be_false
        errors = form.validate
        errors["email"].as_s.should eq("Invalid email format")
        errors["password"].as_s.should eq("Password must be at least 6 characters")
      end
    end
  end

  describe "state management" do
    describe "#email=" do
      it "updates email state" do
        form = Components::Forms::LoginFormComponent.new(csrf_token: "test-token")

        form.email = "test@example.com"
        form.get_state("email").try(&.as_s?).should eq("test@example.com")
        form.changed?.should be_true
      end
      context "at the boundary" do
        it "accepts a one-character local part" do
          form = Components::Forms::LoginFormComponent.new(csrf_token: "token")
          form.password = "123456"
          form.email = "a@b.co"
          form.valid?.should be_true
        end
      end
      context "just past the boundary" do
        it "rejects a missing local part" do
          form = Components::Forms::LoginFormComponent.new(csrf_token: "token")
          form.email = "@b.co"
          form.valid?.should be_false
          form.render.should contain("Invalid email format")
        end
      end
    end

    describe "#password=" do
      it "updates password state" do
        form = Components::Forms::LoginFormComponent.new(csrf_token: "test-token")

        form.password = "agentc-placeholder:form"
        form.get_state("password").try(&.as_s?).should eq("agentc-placeholder:form")
        form.changed?.should be_true
      end
      context "at the boundary" do
        it "becomes valid at the sixth character" do
          form = Components::Forms::LoginFormComponent.new(csrf_token: "token")
          form.email = "a@b.co"
          form.password = "12345"
          form.valid?.should be_false
          form.password = "123456"
          form.valid?.should be_true
        end
      end
      context "just past the boundary" do
        it "returns to invalid after losing one character" do
          form = Components::Forms::LoginFormComponent.new(csrf_token: "token")
          form.email = "a@b.co"
          form.password = "123456"
          form.password = "12345"
          form.valid?.should be_false
          form.render.should contain("Password must be at least 6 characters")
        end
      end
    end

    describe "#submitting=" do
      it "updates submitting state" do
        form = Components::Forms::LoginFormComponent.new(csrf_token: "test-token")

        form.submitting = true
        form.get_state("submitting").try(&.as_bool?).should be_true
        form.changed?.should be_true
      end
      context "at the boundary" do
        it "disables submit while pending" do
          form = Components::Forms::LoginFormComponent.new(csrf_token: "token")
          form.submitting = true
          form.render.should contain("disabled ")
        end
      end
      context "just past the boundary" do
        it "restores the idle button after submission" do
          form = Components::Forms::LoginFormComponent.new(csrf_token: "token")
          form.submitting = true
          form.submitting = false
          form.render.should contain(%(data-state="idle"))
          form.render.should_not contain("Signing in...")
        end
      end
    end

    describe "#error_message=" do
      it "updates error message" do
        form = Components::Forms::LoginFormComponent.new(csrf_token: "test-token")

        form.error_message = "Login failed"
        form.get_state("error_message").try(&.as_s?).should eq("Login failed")
        form.changed?.should be_true
      end
      context "at the boundary" do
        it "clears a previous warning" do
          form = Components::Forms::LoginFormComponent.new(csrf_token: "token")
          form.error_message = "Failed"
          form.error_message = ""
          form.render.should_not contain("Failed")
        end
      end
      context "just past the boundary" do
        it "escapes the first markup character" do
          form = Components::Forms::LoginFormComponent.new(csrf_token: "token")
          form.error_message = "<"
          form.render.should_not contain("><</p>")
          form.render.should contain("&lt;")
        end
      end
    end

    it "tracks multiple state changes" do
      form = Components::Forms::LoginFormComponent.new(csrf_token: "test-token")

      form.email = "user@example.com"
      form.password = "agentc-placeholder:login"
      form.submitting = true

      form.get_state("email").try(&.as_s?).should eq("user@example.com")
      form.get_state("password").try(&.as_s?).should eq("agentc-placeholder:login")
      form.get_state("submitting").try(&.as_bool?).should be_true
      form.changed?.should be_true
    end
  end

  describe "#validate_email" do
    it "validates correct email formats" do
      form = Components::Forms::LoginFormComponent.new(csrf_token: "test-token")

      form.validate_email("user@example.com").should be_true
      form.validate_email("test.user@example.co.uk").should be_true
      form.validate_email("user+tag@example.com").should be_true
    end

    it "rejects invalid email formats" do
      form = Components::Forms::LoginFormComponent.new(csrf_token: "test-token")

      form.validate_email("invalid").should be_false
      form.validate_email("@example.com").should be_false
      form.validate_email("user@").should be_false
      form.validate_email("user @example.com").should be_false
    end
    context "at the boundary" do
      it "accepts a one-letter suffix" do
        form = Components::Forms::LoginFormComponent.new(csrf_token: "token")
        form.validate_email("a@b.c").should be_true
      end
    end
    context "just past the boundary" do
      it "refuses a missing suffix" do
        form = Components::Forms::LoginFormComponent.new(csrf_token: "token")
        form.validate_email("a@b.").should be_false
      end
    end
  end

  describe "user flow scenarios" do
    it "simulates successful login attempt" do
      form = Components::Forms::LoginFormComponent.new(csrf_token: "test-token")

      # User enters email
      form.email = "user@example.com"
      form.valid?.should be_false # Password not entered yet

      # User enters password
      form.password = "agentc-placeholder:login"
      form.valid?.should be_true # Now valid

      # User submits form
      form.submitting = true
      rendered = form.render
      rendered.should contain("Signing in...")
      rendered.should contain("disabled")
    end

    it "simulates failed login with invalid credentials" do
      form = Components::Forms::LoginFormComponent.new(
        csrf_token: "test-token",
        email_value: "wrong@example.com",
        error_message: "Invalid email or password"
      )

      rendered = form.render
      rendered.should contain("Invalid email or password")
      rendered.should contain("value=\"wrong@example.com\"") # Email preserved
    end

    it "simulates failed login with non-existent user" do
      form = Components::Forms::LoginFormComponent.new(
        csrf_token: "test-token",
        email_value: "nonexistent@example.com",
        error_message: "User not found"
      )

      rendered = form.render
      rendered.should contain("User not found")
      rendered.should contain("bg-red-50")
    end

    it "simulates validation errors before submission" do
      form = Components::Forms::LoginFormComponent.new(csrf_token: "test-token")

      # User enters invalid email
      form.email = "bad-email"
      form.valid?.should be_false

      # Render shows validation error
      rendered = form.render
      rendered.should contain("Invalid email format")

      # User corrects email
      form.email = "good@example.com"

      # User enters short password
      form.password = "123"
      form.valid?.should be_false

      # Render shows password error
      rendered = form.render
      rendered.should contain("Password must be at least 6 characters")

      # User corrects password
      form.password = "agentc-placeholder:login"
      form.valid?.should be_true
    end
  end

  describe "css_selector" do
    it "returns correct selector" do
      form = Components::Forms::LoginFormComponent.new(csrf_token: "test-token")

      form.css_selector.should eq(".min-h-full.flex.items-center.justify-center")
    end
  end

  describe "not cacheable" do
    it "is not cacheable (stateful component)" do
      form = Components::Forms::LoginFormComponent.new(csrf_token: "test-token")

      form.cacheable?.should be_false
    end
  end
end
