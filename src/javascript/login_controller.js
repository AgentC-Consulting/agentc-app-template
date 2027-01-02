import { Controller } from "@hotwired/stimulus";

// One sign-in attempt at a time. The allowed moves:
//   idle, refused, failed -> pending              the visitor submits the form
//   pending -> succeeded, refused, failed         a destination, a 403, anything else
//   succeeded -> idle                             Back brings this page up again
// spec/javascript/login_controller_walk.js walks every order of them.
const ANSWER_LIMIT_IN_MILLISECONDS = 30_000;

export default class extends Controller {
  static targets = ["email", "password", "submitButton", "refused", "failed"];

  connect() {
    this.show("idle");
  }

  show(attempt) {
    this.attempt = attempt;
    this.refusedTarget.hidden = attempt !== "refused";
    this.failedTarget.hidden = attempt !== "failed";
    this.toggleSubmitButton();
  }

  isSigningIn() {
    return this.attempt === "pending" || this.attempt === "succeeded";
  }

  toggleSubmitButton() {
    const isEmailValid = this.emailTarget.validity.valid;
    const isPasswordValid = this.passwordTarget.value.length >= 6;
    this.submitButtonTarget.disabled = this.isSigningIn() || !(isEmailValid && isPasswordValid);
  }

  handleInput() {
    this.toggleSubmitButton();
  }

  handleReturn(event) {
    if (event.persisted && this.attempt === "succeeded") this.show("idle");
  }

  async handleSubmit(event) {
    event.preventDefault();
    if (this.isSigningIn()) return;
    const formData = new FormData(this.element);
    this.show("pending");

    try {
      const response = await fetch("/login", {
        method: "POST",
        body: formData,
        headers: {
          "Accept": "application/json",
          "X-CSRF-Token": formData.get("_csrf")
        },
        signal: AbortSignal.timeout(ANSWER_LIMIT_IN_MILLISECONDS)
      });

      if (response.status === 403) return this.show("refused");
      if (!response.ok) throw new Error(`Sign-in answered ${response.status}`);
      const data = await response.json();
      if (!data.redirect_url) throw new Error("Sign-in answered without a destination");
      this.show("succeeded");
      window.location.href = data.redirect_url;
    } catch (error) {
      console.error("Error submitting form:", error);
      this.show("failed");
    }
  }
}
