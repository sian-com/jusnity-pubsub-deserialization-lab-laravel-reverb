#!/bin/sh
# 受信係（bin/listener.php）と HTTP（public/index.php）を、同じコンテナで動かす
set -eu
: > data/marker.log
php bin/listener.php &
exec php -S 0.0.0.0:8080 -t public public/index.php
