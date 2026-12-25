<?php
declare(strict_types=1);

/** ブローカー（Pub/Sub）につなぐ最小のクライアント。 */
final class Broker
{
    public const CHANNEL = 'lab-relay';

    /** @param resource $socket */
    private function __construct(private $socket)
    {
    }

    public static function connect(): self
    {
        $socket = @stream_socket_client('tcp://' . getenv('BROKER_HOST') . ':6379', $code, $message, 3);
        if ($socket === false) {
            throw new RuntimeException("cannot connect to the broker: $message");
        }
        stream_set_timeout($socket, 5);
        $broker = new self($socket);
        $password = (string) getenv('BROKER_PASSWORD');
        if ($password !== '') {
            try {
                $broker->command('AUTH', $password);
            } catch (RuntimeException $e) {
                // ブローカー側にパスワードの設定が無いときは、そのままつなぐ
                if (!str_contains($e->getMessage(), 'without any password configured')) {
                    throw $e;
                }
            }
        }
        $broker->command('PING');
        return $broker;
    }

    /** チャネルへ1件流し、受け取った購読者の数を返す。 */
    public function publish(string $message): int
    {
        return (int) $this->command('PUBLISH', self::CHANNEL, $message);
    }

    /** 購読を始め、届いたメッセージを1件ずつ渡す。接続が切れると例外で抜ける。 */
    public function subscribe(callable $ready, callable $onMessage): void
    {
        $this->command('SUBSCRIBE', self::CHANNEL);
        $ready();
        stream_set_timeout($this->socket, 86400);
        while (true) {
            $reply = $this->read();
            if (is_array($reply) && $reply[0] === 'message') {
                $onMessage($reply[2]);
            }
        }
    }

    private function command(string ...$parts): mixed
    {
        $out = '*' . count($parts) . "\r\n";
        foreach ($parts as $part) {
            $out .= '$' . strlen($part) . "\r\n$part\r\n";
        }
        for ($sent = 0; $sent < strlen($out); $sent += $n) {
            $n = @fwrite($this->socket, substr($out, $sent));
            if (!$n) {
                throw new RuntimeException('the broker closed the connection');
            }
        }
        return $this->read();
    }

    private function read(): mixed
    {
        $line = fgets($this->socket);
        if ($line === false) {
            throw new RuntimeException('the broker closed the connection');
        }
        $value = substr($line, 1, -2);
        return match ($line[0]) {
            '+' => $value,
            ':' => (int) $value,
            '$' => $value === '-1' ? null : substr($this->bytes((int) $value + 2), 0, -2),
            '*' => array_map(fn () => $this->read(), array_fill(0, max(0, (int) $value), null)),
            '-' => throw new RuntimeException("broker error: $value"),
            default => throw new RuntimeException('unexpected reply from the broker'),
        };
    }

    private function bytes(int $length): string
    {
        $data = '';
        while (strlen($data) < $length) {
            $chunk = fread($this->socket, $length - strlen($data));
            if ($chunk === false || $chunk === '') {
                throw new RuntimeException('the broker closed the connection');
            }
            $data .= $chunk;
        }
        return $data;
    }
}
