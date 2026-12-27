FROM caddy:2.11.9-builder@sha256:409a9e515de42fb07fda78ac23b0c37f75d6a039858c399cad3de5c1c97eeeeb AS builder

RUN apk add --no-cache build-base brotli-dev

RUN CGO_ENABLED=1 \
    XCADDY_GO_BUILD_FLAGS="-ldflags='-w -s' -tags=nobadger,nomysql,nopgx" \
    xcaddy build \
    --with github.com/corazawaf/coraza-caddy/v2@v2.7.1 \
    --with pkg.jsn.cam/caddy-defender@v0.10.1 \
    --with github.com/mholt/caddy-ratelimit@v0.1.0 \
    --with github.com/dunglas/caddy-cbrotli@v1.0.1 \
    --with github.com/caddy-dns/vultr@v0.0.0-20250723121531-55bf3e9768be \
    --with github.com/caddy-dns/azure@v0.6.0 \
    --with github.com/caddy-dns/googleclouddns@v1.1.0 \
    --with github.com/caddy-dns/digitalocean@v0.0.0-20250606074528-04bde2867106 \
    --with github.com/caddy-dns/cloudflare@v0.2.4 \
    --with github.com/caddy-dns/route53@v1.6.2 \
    --with github.com/darkweak/souin/plugins/caddy@v1.7.9 \
    --with github.com/darkweak/storages/go-redis/caddy@v0.0.20 \
    --with github.com/darkweak/storages/otter/caddy@v0.0.20 \
    --with github.com/darkweak/storages/simplefs/caddy@v0.0.20 \
    --replace golang.org/x/net=golang.org/x/net@v0.64.0 \
    --replace github.com/corazawaf/coraza/v3=github.com/corazawaf/coraza/v3@v3.9.0 \
    --replace github.com/klauspost/compress=github.com/klauspost/compress@v1.20.2

# The licence texts of Caddy and of every Go module built into the binary, read from the module cache by `go version -m`,
# so the image carries the notices of what it packages (Apache-2.0 asks for them).
RUN set -eu; mkdir -p /licenses; \
    go version -m /usr/bin/caddy | awk '$1 == "dep" {print $2 "@" $3}' | sort -u | while read -r m; do \
      dir=$(go mod download -json "$m" 2>/dev/null | sed -n 's/^[[:space:]]*"Dir": "\(.*\)",$/\1/p'); \
      [ -n "$dir" ] || continue; \
      for f in "$dir"/LICENSE* "$dir"/LICENCE* "$dir"/COPYING* "$dir"/NOTICE*; do \
        [ -f "$f" ] || continue; mkdir -p "/licenses/${m%@*}"; cp "$f" "/licenses/${m%@*}/"; \
      done; \
    done; \
    test -f /licenses/github.com/caddyserver/caddy/v2/LICENSE

FROM caddy:2.11.9@sha256:ba5419d52b77fc3e52d78418342ed27f009d9d36dbae790d12a5dfbbde1b4ab7

LABEL org.opencontainers.image.title="caddy" \
      org.opencontainers.image.description="Caddy with Coraza WAF, rate limiting, IP blocking, Brotli, Souin cache and 6 DNS providers" \
      org.opencontainers.image.source="https://github.com/sitespanel/caddy-docker" \
      org.opencontainers.image.licenses="Apache-2.0"

# Alpine security fixes released after the upstream caddy image was built (a fixable critical CVE stops the image build).
RUN apk upgrade --no-cache
RUN apk add --no-cache acl brotli-libs gosu
COPY --from=builder /usr/bin/caddy /usr/bin/caddy
# No file capability on the binary: SitesPanel runs Caddy unprivileged on port 8080 with every capability dropped and no-new-privileges, and the
# kernel refuses to run a binary whose file capability is outside the bounding set. Binding a low port as a non-root user needs it set again.
RUN setcap -r /usr/bin/caddy 2>/dev/null || true; ! getcap /usr/bin/caddy | grep -q cap_
COPY --from=builder /licenses /usr/share/licenses/caddy-image
