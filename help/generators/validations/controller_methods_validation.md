# Controller Methods Validation

`before_action` and `after_action` accept a block as their only parameter.

```crystal
before_action { puts "Hello" }
after_action { puts "Goodbye" }
```

In a public controller, narrow the optional account before using it.

```crystal
if account = current_user
  email = account.email
end
```

An action on `Authenticated::BaseAuthenticatedController` can read `current_user.email` directly.
