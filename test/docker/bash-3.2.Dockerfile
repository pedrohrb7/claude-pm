FROM bash:3.2@sha256:c96e207d53f6a1cd1758e53319fb534940b0715547f0db50b498e36db743015a
RUN apk add --no-cache coreutils findutils grep sed procps-ng util-linux-misc zsh fish \
 && adduser -D tester
USER tester
WORKDIR /src
ENV CLAUDE_PM_TEST_BASH=/usr/local/bin/bash \
    CLAUDE_PM_TEST_REQUIRE_BASH=3 \
    CLAUDE_PM_TEST_STRICT=1
CMD ["bash", "test/run.sh"]
