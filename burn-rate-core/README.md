# burn_rate_core

Everything the Burn Rate app needs that isn't UI:

- `BurnRateClient`: typed client for `burn-rate-api`. It throws `ApiException`
  when the server answers with an error, and `ApiConnectionException` when there
  is no usable answer.
- `MoneyFormat`: converts between text and integer minor units.
- `totalsByCategory`, `totalForCategory`, `monthlySummaries`: pure functions
  over a list of transactions. They never add different currencies together.

See [example/burn_rate_core_example.dart](example/burn_rate_core_example.dart).
`bin/try.dart` is a quick manual run against a server on `localhost:8080`.
