<?php
declare(strict_types=1);

/** 配信先のアプリ。ノードの間では、直列化した形でメッセージの application に入れて渡す。 */
final class AppRef
{
    private const APPS = ['app-notice' => 'お知らせ配信（架空）', 'app-chat' => '社内チャット（架空）'];

    public function __construct(public readonly string $id, public readonly string $name)
    {
    }

    public static function find(mixed $id): ?self
    {
        return is_string($id) && isset(self::APPS[$id]) ? new self($id, self::APPS[$id]) : null;
    }
}
