import path from 'node:path';

export interface AttendanceConfig {
  presentConfirmationSeconds: number;
  minObservations: number;
  awayGraceSeconds: number;
  leftThresholdSeconds: number;
  lateThresholdSeconds: number;
  veryLateThresholdSeconds: number;
  /** how often to store an occupancy sample */
  occupancySampleSeconds: number;
  /**
   * iPhones in the background only report region enter/exit (no continuous readings). While iOS says the
   * phone is inside the room, silence is tolerated for this long before the student is marked away.
   */
  regionStaleSeconds: number;
  /**
   * Proximity gate (dBm). A reading only counts when the phone is at least this close to a scanner:
   * -60 is roughly 1 m from an ESP32 at full power, -55 about half a metre, -70 a few metres.
   * iOS region-enter events carry no signal strength, so with a gate set they no longer count on their own.
   * null turns the gate off (any reading the scanner hears counts).
   */
  minRssi: number | null;
  /**
   * Looser gate (dBm) for a student who is already detected or present, so normal signal wobble
   * (hand position, body blocking) does not flip them away and back. Checking in and returning after
   * being marked away still need [minRssi]. null means the same value as minRssi.
   */
  stayRssi: number | null;
}

/** MIN_RSSI in .env: a negative dBm value, or "off" to accept any distance. Defaults to -60 (≈1 m). */
function minRssiFromEnv(): number | null {
  const raw = (process.env.MIN_RSSI ?? '').trim().toLowerCase();
  if (raw === 'off' || raw === 'none') return null;
  const n = Number(raw);
  return raw !== '' && Number.isFinite(n) && n < 0 ? n : -60;
}
const MIN_RSSI = minRssiFromEnv();

/** STAY_RSSI in .env: a negative dBm value at or below MIN_RSSI. Defaults to -75 (a few metres). */
function stayRssiFromEnv(): number | null {
  const n = Number((process.env.STAY_RSSI ?? '').trim());
  const v = (process.env.STAY_RSSI ?? '').trim() !== '' && Number.isFinite(n) && n < 0 ? n : -75;
  return MIN_RSSI == null ? null : Math.min(v, MIN_RSSI);
}
const STAY_RSSI = stayRssiFromEnv();

export const REAL_CONFIG: AttendanceConfig = {
  presentConfirmationSeconds: 60,
  minObservations: 3,
  awayGraceSeconds: 180,
  leftThresholdSeconds: 600,
  lateThresholdSeconds: 300,
  veryLateThresholdSeconds: 1200,
  occupancySampleSeconds: 30,
  regionStaleSeconds: 5400, // a closed iPhone stays present until iOS reports the exit or the class ends
  minRssi: MIN_RSSI,
  stayRssi: STAY_RSSI,
};

export const DEMO_CONFIG: AttendanceConfig = {
  presentConfirmationSeconds: 6,
  minObservations: 2,
  awayGraceSeconds: 12,
  leftThresholdSeconds: 40,
  lateThresholdSeconds: 60,
  veryLateThresholdSeconds: 180,
  occupancySampleSeconds: 5,
  regionStaleSeconds: 3600,
  minRssi: MIN_RSSI,
  stayRssi: STAY_RSSI,
};

/**
 * How often a phone that is already present should send a reading: three chances inside the away grace,
 * so one missed or weak reading never marks a student away. 4 s in demo mode, 60 s in a real class.
 * Phones that are checking in or returning still report every few seconds.
 */
export function reportEverySeconds(c: AttendanceConfig): number {
  return Math.max(3, Math.min(60, Math.floor(c.awayGraceSeconds / 3)));
}

export const config = {
  port: Number(process.env.PORT ?? 4000),
  host: process.env.HOST ?? '0.0.0.0',
  dbPath: process.env.DB_PATH ?? path.join(import.meta.dirname, '../data/smartclass.db'),
  authSecret: process.env.AUTH_SECRET ?? 'dev-auth-secret-change-me',
  /** bearer token lifetime */
  authTtlSeconds: 60 * 60 * 24 * 30,
  /** allowed clock skew for signed scanner requests */
  scannerSkewSeconds: 300,
  /** scanner considered offline after this many seconds without heartbeat */
  scannerOnlineSeconds: 75,
  /** engine tick period */
  tickMs: 2000,
  /** BLE token window */
  tokenWindowSeconds: 60,
  /** how many readings to keep in memory per student */
  readingsRingSize: 80,
  /** window (s) used for zone estimation */
  zoneWindowSeconds: 20,
  zoneVotes: 10,
  zoneVoteThreshold: 7,
  /** path of the built dashboard, served if present */
  dashboardDist: path.join(import.meta.dirname, '../../dashboard/dist'),
  /** SmartClass iBeacon UUID (fixed) */
  beaconUuid: '5C0A7A1D-5C1A-4C1A-B1E5-000000000001',
  /**
   * Hackathon convenience: with a single ESP32 shared across "rooms", evidence heard in a room with no
   * class counts for the ONLY active class. Off by default — in production evidence must match the room.
   */
  singleRoomDemo: process.env.SINGLE_ROOM_DEMO === 'true',
};

let clockOffsetSeconds = 0;
/** unix seconds; tests can shift it with _advanceClock */
export const now = (): number => Math.floor(Date.now() / 1000) + clockOffsetSeconds;
export const nowMs = (): number => Date.now() + clockOffsetSeconds * 1000;
export function _advanceClock(seconds: number): void {
  clockOffsetSeconds += seconds;
}
