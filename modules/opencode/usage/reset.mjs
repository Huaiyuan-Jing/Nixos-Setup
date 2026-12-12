const timestamp = /^(\d{4}-\d\d-\d\d)T(?:[01]\d|2[0-3]):[0-5]\d:[0-5]\d(?:\.\d+)?(?:Z|[+-]\d\d:\d\d)$/;

export function parseReset(value) {
  if (typeof value !== "string") return null;
  const match = timestamp.exec(value);
  if (!match) return null;
  // Date.parse normalizes dates like February 30. Check the calendar day
  // before applying the offset, which may legitimately change the UTC day.
  const day = new Date(`${match[1]}T00:00:00Z`);
  if (!Number.isFinite(day.getTime()) || day.toISOString().slice(0, 10) !== match[1]) return null;
  const time = Date.parse(value);
  return Number.isFinite(time) ? time : null;
}
