FROM node:lts-alpine@sha256:454d0b047f8c94058fee4e5c4c05c6ff84eb61989321c334cbb6f343f295a9eb as build-container

WORKDIR "/app"

COPY package*.json "/app/"
RUN apk add --no-cache --update bash && \
    npm ci --verbose

COPY . "/app/"
RUN npm run build && \
    rm -rf ./.github ./src ./test ./node_modules


# TEMPORARY workaround for #629: pyatv's CLI scripts crash on Python >= 3.14
# ("There is no current event loop in thread 'MainThread'", see
# postlund/pyatv#2959). asyncio.get_event_loop() no longer creates an implicit
# loop there, and pyatv 0.18.0 (latest) still relies on it. The upstream
# ghcr.io/postlund/pyatv image runs on Python 3.14, so stay on a Python 3.13
# Alpine base until a pyatv release contains the fix. The python base image is
# therefore excluded from Dependabot updates in .github/dependabot.yml.
# REVERT together with that ignore once upstream is fixed.
FROM python:3.13.18-alpine3.24
ARG NODE_ENV=production
ENV NODE_ENV=$NODE_ENV
WORKDIR "/app"

RUN pip install --no-cache-dir --only-binary=:all: "pyatv==0.18.0"

# Guard against the pyatv CLI regression (no device needed) by starting both
# tools once. Note: `atvremote --version` exits 1 even when healthy (pyatv
# behaviour), so check its output instead of the exit code.
RUN atvscript --help > /dev/null && atvremote --version | grep -q '^atvremote 0\.'

RUN apk add --no-cache --update nodejs npm bash dumb-init && \
    addgroup -g 1000 app && \
    adduser -u 1000 -G app -s /bin/sh -D app && \
    ln -s /app/dist/bin/cli.mjs /usr/local/bin/pyatv-mqtt-bridge

COPY package*.json "/app/"
RUN npm ci --only-production

COPY . "/app"
USER app

ENTRYPOINT ["/usr/bin/dumb-init", "--"]
CMD ["pyatv-mqtt-bridge", "config.json"]
