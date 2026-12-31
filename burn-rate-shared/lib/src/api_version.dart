/// Goes up when the app needs something that older servers don't have, so the
/// app can tell that the server has to be updated.
const apiVersion = 1;

/// The response header in which the server sends its [apiVersion].
const apiVersionHeader = 'burn-rate-api-version';
