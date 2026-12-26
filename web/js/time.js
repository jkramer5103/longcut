/** Unix seconds for "on day `date` at `hour` o'clock" in the place's time zone. */
export function at(date, hour, timeZone) {
  const t = Date.parse(`${date}T00:00:00Z`) / 1000 + hour * 3600;
  const p = Object.fromEntries(new Intl.DateTimeFormat('en-US', { timeZone, hourCycle: 'h23', year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit' })
    .formatToParts(t * 1000).map((x) => [x.type, x.value]));
  return t - (Date.UTC(p.year, p.month - 1, p.day, p.hour, p.minute) / 1000 - t);
}
