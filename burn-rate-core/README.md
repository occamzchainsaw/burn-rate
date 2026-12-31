# burn_rate_core

Everything the Burn Rate app needs that isn't UI:

- `BurnRateClient`: typed client for `burn-rate-api`. It throws `ApiException`
  when the server answers with an error, and `ApiConnectionException` when there
  is no usable answer.
- `LocalStore`: this device's own copy of all data in a SQLite file. Everything
  can be read and changed without a server. Changes wait in it until they are
  sent.
- `Syncer`: sends the waiting changes and takes over what the server has. When
  an item was changed on two devices, the last one to sync wins.
- `MoneyFormat`: converts between text and integer minor units.
- `totalsByCategory`, `totalForCategory`, `monthlySummaries`: pure functions
  over a list of transactions. They never add different currencies together.

See [example/burn_rate_core_example.dart](example/burn_rate_core_example.dart).
`bin/try.dart` is a quick manual run against a server on `localhost:8080`.
