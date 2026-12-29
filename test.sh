#!/bin/bash
# Runs the image in $IMAGE with stand-ins for Tailscale and for two apps, and updates one of them.
set -euo pipefail
work=$(mktemp -d)
cd "$work"
trap 'echo "Failed at line $LINENO"; docker logs hub' ERR

mkdir stand-ins app
printf '#!/bin/sh\nexec sleep 600\n' > stand-ins/tailscaled
printf '#!/bin/sh\necho "tailscale $*"\n' > stand-ins/tailscale
cat > app/server <<'PERL'
#!/usr/bin/perl
use IO::Socket;
use IO::Socket::UNIX;
my ($at, $version) = @ARGV;
unlink $at;
my $server = $at =~ m{^/} ? IO::Socket::UNIX->new(Local => $at, Listen => 5) : IO::Socket::INET->new(LocalAddr => "127.0.0.1:$at", Listen => 5, ReuseAddr => 1);
while (my $client = $server->accept) {
  1 while ($_ = <$client>) && !/^\r?\n$/;
  my $body = "$version " . join(",", grep { /^(LISTED|OTHER)$/ } sort keys %ENV);
  print $client "HTTP/1.0 200 OK\r\nContent-Length: " . length($body) . "\r\n\r\n$body";
}
PERL
printf '#!/bin/sh\nexec ./server "$1" "$(cat version)"\n' > app/run
printf '#!/bin/sh\ncat version >> /data/released\n' > app/release
chmod +x stand-ins/* app/*
cat > apps.json <<'JSON'
[
  { "name": "one", "run": "./run /run/one/http.sock", "serve": "unix:/run/one/http.sock", "secrets": ["LISTED"], "release": "./release" },
  { "name": "two", "run": "./run 8080", "serve": "8080", "secrets": [] }
]
JSON

docker run -d --name hub --memory 512m -v "$work/apps.json:/hub/page/apps.json" -v "$work/stand-ins/tailscaled:/usr/local/bin/tailscaled" \
  -v "$work/stand-ins/tailscale:/usr/local/bin/tailscale" -e TS_AUTHKEY=none -e LISTED=yes -e OTHER=no "$IMAGE"
install() { echo "$2" > app/version; tar -czC app . | docker exec -i hub /hub/install.sh "$1"; }
one() { docker exec hub curl -s --unix-socket /run/one/http.sock http://localhost/; }
two() { docker exec hub curl -s http://127.0.0.1:8080/; }
pid() { docker exec hub cat "/run/hub/$1.pid"; }

echo "An app that cannot start is tried again, and each app has an address"
for _ in $(seq 20); do test "$(docker logs hub 2>&1 | grep -c 'one stopped')" -ge 2 && break; sleep 1; done
docker logs hub > log 2>&1
test "$(grep -c 'one stopped' log)" -ge 2
grep -F 'one.sock serve --bg unix:/run/one/http.sock' log
grep -F 'two.sock serve --bg 8080' log
grep -F 'hub.sock serve --bg /hub/page' log

echo "An app gets its first version, and only the secrets it lists"
install one v1
install two v1
test "$(one)" = 'v1 LISTED'
test "$(two)" = 'v1 '

echo "Updating one app runs its release command and leaves the other running"
two=$(pid two)
sleep 1
install one v2
test "$(one)" = 'v2 LISTED'
test "$(docker exec hub cat /data/released | xargs)" = 'v1 v2'
test "$(pid two)" = "$two"

echo "A failed release command changes nothing"
one=$(pid one)
cp app/release release
printf '#!/bin/sh\nexit 1\n' > app/release
sleep 1
if install one v3; then false; fi
test "$(one)" = 'v2 LISTED'
test "$(pid one)" = "$one"
cp release app/release

echo "Half an upload changes nothing"
sleep 1
tar -czC app . > whole.tar.gz
head -c 300 whole.tar.gz > half.tar.gz
if docker exec -i hub /hub/install.sh one < half.tar.gz; then false; fi
test "$(pid one)" = "$one"

echo "A version that does not start is replaced by the one before it"
cp app/run run
printf '#!/bin/sh\nexit 1\n' > app/run
if install one v4; then false; fi
test "$(one)" = 'v2 LISTED'
test "$(pid two)" = "$two"
cp run app/run

echo "An app the hub does not know is refused"
if install three v1; then false; fi

echo "The versions are still there after a restart, and the machine stops when asked"
docker stop --time 15 hub
test "$(docker inspect --format '{{.State.ExitCode}}' hub)" = 0
docker start hub
for _ in $(seq 20); do test "$(one)$(two)" = 'v2 LISTEDv1 ' && break; sleep 1; done
test "$(one)$(two)" = 'v2 LISTEDv1 '
docker rm -f hub
