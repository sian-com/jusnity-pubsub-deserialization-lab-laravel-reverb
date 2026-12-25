<?php
// 運用・検証用：標準入力の文字列を、そのまま1件のメッセージとしてチャネルへ流す。受け取った購読者の数を表示する
declare(strict_types=1);

require __DIR__ . '/../src/bootstrap.php';

echo Broker::connect()->publish((string) stream_get_contents(STDIN)), "\n";
