<?php
// 受信係：ブローカーのチャネルを購読し、届いたメッセージを IncomingHandler に渡し続ける
declare(strict_types=1);

require __DIR__ . '/../src/bootstrap.php';

$subscribed = DATA_DIR . '/subscribed';
$handler = new IncomingHandler();
while (true) {
    try {
        Broker::connect()->subscribe(
            static fn () => touch($subscribed),
            static function (string $raw) use ($handler): void {
                try {
                    $handler->handle($raw);
                } catch (Throwable $e) { // 処理できないメッセージは捨てて、次を待つ
                    fwrite(STDERR, 'listener: message dropped: ' . $e::class . "\n");
                }
            },
        );
    } catch (Throwable $e) {
        fwrite(STDERR, 'listener: ' . $e->getMessage() . "\n");
    }
    @unlink($subscribed);
    sleep(1);
}
