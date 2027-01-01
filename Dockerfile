# The bootstrap image and compiler source match Amber 2.0.0-rc.1's Linux job.
FROM crystallang/crystal:1.22.1-build@sha256:037cc42d8a270f73754aeeca48cb2fcdaa5f883b24a7751ad994bd0fc465cee2 AS toolchain
WORKDIR /opt/alpha
ADD --checksum=sha256:e2763e2501ed1fb9ffe14fecb014c341735da5d84bc51378fae6281185d481b4 https://github.com/crimson-knight/crystal/releases/download/v1.22.3-incremental-12/crystal-alpha-1.22.3-incremental-12.tar.gz /tmp/alpha.tar.gz
RUN tar xzf /tmp/alpha.tar.gz --strip-components=1 && \
    timeout 840 make crystal FLAGS=--no-debug CRYSTAL_CONFIG_BUILD_COMMIT=add764b && \
    test -x .build/crystal && ln -s crystal bin/crystal-alpha
ENV PATH="/opt/alpha/bin:${PATH}"
ADD --checksum=sha256:6e588ab8a1e0a1c2981f4108f73e6ce6f7daee7ddfe4182d73836bae12d234f4 https://github.com/crimson-knight/shards/releases/download/v2025.11.25.14/minecart-linux-x86_64.tar.gz /tmp/minecart.tar.gz
RUN tar xzf /tmp/minecart.tar.gz -C /usr/local/bin minecart && \
    crystal-alpha --version | grep -F 'Crystal 1.22.3 [add764b]' && \
    minecart --version | grep -F 'Minecart 2025.11.25.14 '

FROM toolchain AS dependencies
WORKDIR /app
COPY shard.yml shard.lock ./
RUN minecart install --frozen --skip-postinstall --skip-executables --skip-ai-docs --skip-ai-assistant
COPY config config
COPY db db
COPY public public
ADD --checksum=sha256:23deecdac6f36c08e8f39fbed6b27f60c850cacad3a34eb71194462b7b1647f3 https://cdn.jsdelivr.net/npm/@hotwired/stimulus@3.2.2/dist/stimulus.js /app/public/vendor/stimulus-3.2.2.js
ADD --checksum=sha256:22b55635ee2fa87f977c1deb6c1458603792eaf7d26a933be1e3172c2af7f78b https://cdn.jsdelivr.net/npm/@hotwired/turbo@7.3.0/dist/turbo.es2017-esm.js /app/public/vendor/turbo-7.3.0.js
COPY src src
COPY .amber.yml .crystal-flags ./
RUN mkdir -p bin && timeout 840 crystal-alpha build -Dwithout_mt --error-on-warnings db/micrate.cr -o bin/migrate

FROM dependencies AS ci
COPY spec spec
COPY README.md ./
RUN crystal-alpha tool format --check src config db spec
RUN timeout 840 crystal-alpha build -Dwithout_mt --error-on-warnings db/seeds.cr -o bin/seeds
RUN timeout 840 crystal-alpha build -Dwithout_mt --error-on-warnings src/agentc_app_template_oss.cr -o bin/app

FROM dependencies AS release
RUN timeout 840 crystal-alpha build --release -Dwithout_mt --error-on-warnings src/agentc_app_template_oss.cr -o bin/app

# Use the same Linux libraries as the build stage.
FROM crystallang/crystal:1.22.1-build@sha256:037cc42d8a270f73754aeeca48cb2fcdaa5f883b24a7751ad994bd0fc465cee2
WORKDIR /app
COPY --from=release /app/bin/app ./agentc_app_template_oss
COPY --from=release /app/bin/migrate ./bin/migrate
COPY --chmod=755 migrate.sh ./
COPY db/migrations db/migrations
COPY config config
COPY src/locales src/locales
COPY src/javascript src/javascript
COPY --from=release /app/public public
ENV AMBER_ENV=production APP_ENV=production HOST=0.0.0.0
EXPOSE 3000
CMD ["./agentc_app_template_oss"]
