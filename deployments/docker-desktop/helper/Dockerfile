# Runs Fortinet's Linux deployment CLI against Docker Desktop's engine.
# Contains no Fortinet material: the CLI is copied into a volume at setup time.
FROM docker:29-cli
RUN apk add --no-cache bash openssl curl gawk coreutils iproute2 util-linux \
      tar grep sed findutils procps ncurses \
 && adduser -D -u 1000 operator \
 && addgroup operator root
# The CLI refuses to run as root. Membership of group root (gid 0) gives this
# user access to the mounted Docker socket, which is root-equivalent on the engine.
USER operator
WORKDIR /home/operator
