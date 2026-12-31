# Build from the repository root, see compose.yaml:
# the API depends on ../burn-rate-shared.
FROM dart:3.14 AS build

WORKDIR /src
COPY burn-rate-shared/pubspec.yaml burn-rate-shared/
COPY burn-rate-api/pubspec.* burn-rate-api/
WORKDIR /src/burn-rate-api
RUN dart pub get --enforce-lockfile

COPY burn-rate-shared ../burn-rate-shared
COPY burn-rate-api .
RUN dart build cli --target bin/server.dart -o output
RUN mkdir /data

# /runtime holds the few system libraries that the compiled server needs.
FROM scratch
COPY --from=build /runtime/ /
COPY --from=build /src/burn-rate-api/output/bundle/ /app/
COPY --from=build --chown=1000:1000 /data /data

# Links the image to the repository on GitHub.
LABEL org.opencontainers.image.source=https://github.com/occamzchainsaw/burn-rate

ARG VERSION=development
ENV BURN_RATE_VERSION=$VERSION

USER 1000
ENV BURN_RATE_DB=/data/burn_rate.db
ENV BURN_RATE_BACKUP_DIR=/data/backups
EXPOSE 8080
CMD ["/app/bin/server"]
