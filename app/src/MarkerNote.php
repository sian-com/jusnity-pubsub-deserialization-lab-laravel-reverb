<?php
declare(strict_types=1);

/** 検証用の無害な目印。配信にも集計にも使わない。直列化した形から生成されると、記録だけを残す。 */
final class MarkerNote
{
    public function __construct(public mixed $label = null)
    {
    }

    public function __wakeup(): void
    {
        MarkerLog::record(self::class, $this->label);
    }
}
