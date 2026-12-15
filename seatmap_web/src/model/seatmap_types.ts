import type { SeatIndex } from 'seatchart';

export type VenueType = 'classroom' | 'lecture_hall';

export interface VenueConfig {
  building: string;
  hall: string;
  type: VenueType;
  row: number;
  column: number;
  aisle: number;
  aisles?: number[];
}

export interface SeatOccupant {
  seatCode: string;
  matricId: string;
  studentName: string;
  firstName: string;
  section: string;
  isCheckedOut: boolean;
  isVerified: boolean;
}

export interface SeatMapSnapshot {
  venue: VenueConfig;
  occupants: SeatOccupant[];
  selectedSeats: string[];
  searchQuery: string;
}

export interface ViewportTransform {
  scale: number;
  tx: number;
  ty: number;
}

export type BridgeOutgoingEvent =
  | { type: 'ready' }
  | { type: 'seatTap'; seatCode: string }
  | { type: 'selectionChanged'; selectedSeats: string[] }
  | { type: 'viewportChanged'; isDefaultView: boolean; scale: number };

declare global {
  interface Window {
    SeatTapChannel?: {
      postMessage: (message: string) => void;
    };
    SeatTapBridge?: {
      updateState: (payload: SeatMapSnapshot | string) => void;
      resetView?: () => void;
    };
  }
}

const LECTURE_HALL_KEYWORDS = /\b(lecture|dk\d*|dewan|auditorium|theater|theatre|dsi|hall\s*l)\b/i;

/**
 * Normalizes a venue type string from Firestore, URL query parameters, or bridge JSON.
 * Falls back to sensible inference from venue geometry & hall name when omitted on legacy docs.
 */
export function normalizeVenueType(
  rawType: unknown,
  fallback?: { hall?: string; row?: number; column?: number },
): VenueType {
  if (typeof rawType === 'string') {
    const cleaned = rawType.trim().toLowerCase().replace(/[\s-]+/g, '_');
    if (cleaned === 'lecture_hall' || cleaned === 'lecturehall' || cleaned === 'lecture') {
      return 'lecture_hall';
    }
    if (cleaned === 'classroom' || cleaned === 'class_room' || cleaned === 'class') {
      return 'classroom';
    }
  }

  const cols = fallback?.column ?? 0;
  const rows = fallback?.row ?? 0;
  const hall = fallback?.hall ?? '';
  if (cols >= 6 || rows * cols >= 40 || LECTURE_HALL_KEYWORDS.test(hall)) {
    return 'lecture_hall';
  }
  return 'classroom';
}

export function formatVenueTypeLabel(type: VenueType): string {
  return type === 'lecture_hall' ? 'Lecture Hall' : 'Classroom';
}

/**
 * Normalizes aisle positions (`number`, `number[]`, or CSV string) into sorted unique
 * interior column indices (`1 .. columns - 1`).
 */
export function parseAisles(raw: unknown, columns: number, fallbackAisle?: number): number[] {
  const valid = new Set<number>();
  const addIfValid = (n: number): void => {
    const floored = Math.floor(n);
    if (Number.isFinite(floored) && floored > 0 && floored < columns) {
      valid.add(floored);
    }
  };

  if (typeof raw === 'number') {
    addIfValid(raw);
  } else if (Array.isArray(raw)) {
    for (const item of raw) {
      if (typeof item === 'number') {
        addIfValid(item);
      } else if (typeof item === 'string') {
        const parsed = Number.parseInt(item.trim(), 10);
        if (Number.isFinite(parsed)) addIfValid(parsed);
      }
    }
  } else if (typeof raw === 'string' && raw.trim()) {
    for (const part of raw.split(',')) {
      const parsed = Number.parseInt(part.trim(), 10);
      if (Number.isFinite(parsed)) addIfValid(parsed);
    }
  }

  if (valid.size === 0 && typeof fallbackAisle === 'number') {
    addIfValid(fallbackAisle);
  }

  return Array.from(valid).sort((a, b) => a - b);
}

/**
 * Converts a 0-based row index to alphabetic row letters (`0 -> A`, `25 -> Z`, `26 -> AA`).
 */
export function seatRowLabel(rowIndex: number): string {
  let n = Math.max(0, Math.floor(rowIndex));
  let label = '';
  do {
    label = String.fromCharCode(65 + (n % 26)) + label;
    n = Math.floor(n / 26) - 1;
  } while (n >= 0);
  return label;
}

/**
 * Converts a Seatchart 0-based `{ row, col }` index into a SeatTap seat code (`A1`, `B2`).
 */
export function formatSeatCode(index: SeatIndex): string {
  return `${seatRowLabel(index.row)}${index.col + 1}`;
}

/**
 * Parses a SeatTap seat code (`A1`, `B2`, `AA12`) into a 0-based Seatchart `SeatIndex`.
 */
export function parseSeatCode(rawCode: string): SeatIndex | null {
  const cleaned = rawCode.trim().toUpperCase();
  const match = /^([A-Z]+)(\d+)$/.exec(cleaned);
  if (!match) return null;

  const letters = match[1];
  const colNum = Number.parseInt(match[2], 10);
  if (!Number.isFinite(colNum) || colNum < 1) return null;

  let rowNum = 0;
  for (let i = 0; i < letters.length; i += 1) {
    rowNum = rowNum * 26 + (letters.charCodeAt(i) - 64);
  }
  return { row: rowNum - 1, col: colNum - 1 };
}

/**
 * Matches a search query against a seat code or its assigned student's name / matric ID.
 */
export function matchesSearchQuery(
  rawQuery: string,
  seatCode: string,
  occupant: SeatOccupant | undefined,
): boolean {
  const q = rawQuery.trim().toLowerCase();
  if (!q) return false;
  if (seatCode.toLowerCase().includes(q)) return true;
  if (!occupant) return false;
  return (
    occupant.studentName.toLowerCase().includes(q) ||
    occupant.matricId.toLowerCase().includes(q)
  );
}
