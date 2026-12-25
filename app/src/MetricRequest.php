<?php
declare(strict_types=1);

/** 全ノードへの集計の依頼。直列化した形で、種別 metrics のメッセージの payload に入れて渡す。 */
final class MetricRequest
{
    public function __construct(public readonly string $key, public readonly MetricKind $kind)
    {
    }
}
