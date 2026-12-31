// Answers of invitation-status as CONTRACTS.md section 19 describes them. Invented data.
const NOW = Date.parse("2027-01-05T10:00:00Z");
const iso = (ms) => new Date(ms).toISOString();

export const answer = (changes) => ({
  state: "READY",
  serverTime: iso(NOW),
  communityName: "Porta Demo",
  timeZone: "Asia/Jerusalem",
  guestName: "Noa",
  gate: { id: "5eed0002-0000-4000-8000-000000000001", name: "Main gate", active: true },
  validFrom: "2027-01-05T08:00:00Z",
  validUntil: "2027-01-05T12:00:00Z",
  remainingOpenings: 2,
  ...changes,
});
export const READY = answer({});
export const NOT_STARTED = (inMs) => {
  const start = iso(NOW + inMs);
  const end = iso(NOW + inMs + 3_600_000);
  return answer({
    state: "NOT_STARTED",
    validFrom: start,
    validUntil: end,
    nextWindowStart: start,
    nextWindowEnd: end,
  });
};
