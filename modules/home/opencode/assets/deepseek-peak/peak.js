// Пиковые цены DeepSeek на OpenCode Go: пн-пт 01:00-04:00 и 06:00-10:00 UTC.
// Считается в UTC, чтобы не зависеть от таймзоны машины и перевода часов.
// Возвращает минут до конца окна, либо null если сейчас off-peak.

export function peakLeft(now) {
  const day = now.getUTCDay();
  if (day === 0 || day === 6) return null;
  const mins = now.getUTCHours() * 60 + now.getUTCMinutes();
  const end = mins >= 60 && mins < 240 ? 240 : mins >= 360 && mins < 600 ? 600 : null;
  return end === null ? null : end - mins;
}
