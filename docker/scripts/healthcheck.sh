#!/usr/bin/env sh
set -eu

# PHP reads the container environment; the shell must not expand it.
# shellcheck disable=SC2016
php -r '
$s = @fsockopen("127.0.0.1", 9000);
if (!$s) { exit(1); }
fclose($s);
'
