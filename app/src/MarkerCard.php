<?php
declare(strict_types=1);

/** 検証用の無害な目印（2つめ）。MarkerNote とは別の呼ばれ方で、同じように記録だけを残す。 */
final class MarkerCard
{
    public function __construct(public mixed $label = null)
    {
    }

    public function __serialize(): array
    {
        return ['label' => $this->label];
    }

    public function __unserialize(array $data): void
    {
        $this->label = $data['label'] ?? null;
        MarkerLog::record(self::class, $this->label);
    }
}
