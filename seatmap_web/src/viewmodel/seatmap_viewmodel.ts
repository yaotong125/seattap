import type { Options, SeatIndex } from 'seatchart';
import {
  formatSeatCode,
  matchesSearchQuery,
  normalizeVenueType,
  parseAisles,
  parseSeatCode,
  seatRowLabel,
  type SeatMapSnapshot,
  type SeatOccupant,
  type VenueConfig,
  type VenueType,
} from '../model/seatmap_types';

export type SeatVisualTypeKey =
  | 'default'
  | 'emptyMatch'
  | 'occupied'
  | 'occupiedVerified'
  | 'occupiedMatch'
  | 'occupiedVerifiedMatch'
  | 'checkedOut'
  | 'checkedOutVerified'
  | 'checkedOutMatch'
  | 'checkedOutVerifiedMatch';

export function resolveSeatTypeKey(
  occupant: SeatOccupant | undefined,
  isSearchMatch: boolean,
): SeatVisualTypeKey {
  if (!occupant) {
    return isSearchMatch ? 'emptyMatch' : 'default';
  }
  if (occupant.isCheckedOut) {
    if (occupant.isVerified && isSearchMatch) return 'checkedOutVerifiedMatch';
    if (occupant.isVerified) return 'checkedOutVerified';
    if (isSearchMatch) return 'checkedOutMatch';
    return 'checkedOut';
  }
  if (occupant.isVerified && isSearchMatch) return 'occupiedVerifiedMatch';
  if (occupant.isVerified) return 'occupiedVerified';
  if (isSearchMatch) return 'occupiedMatch';
  return 'occupied';
}

/**
 * Displays ONLY the seat code (`A1`, `B2`) on each cinema chair icon—never student names.
 */
export function formatSeatTileLabel(seatCode: string): string {
  return seatCode.trim().toUpperCase();
}

/**
 * Computes `seatchart` column walking aisles based on venue type & configured aisles:
 * - `classroom`: single walking aisle (or explicitly configured aisles).
 * - `lecture_hall`: multi-aisle winged auditorium layout (Left Wing | Center Block | Right Wing)
 *   for wide halls (`columns >= 6`) when explicit multi-aisles are not specified.
 */
export function resolveColumnSpacers(venue: VenueConfig): number[] {
  const columns = Math.max(1, Math.floor(venue.column || 4));
  const explicit = parseAisles(venue.aisles, columns);

  if (venue.type === 'lecture_hall') {
    if (explicit.length >= 2) {
      return explicit;
    }
    if (columns >= 6) {
      const wing = columns >= 10 ? Math.round(columns * 0.28) : 2;
      const rightStart = columns - wing;
      if (wing > 0 && rightStart > wing && rightStart < columns) {
        return [wing, rightStart];
      }
    }
  }

  if (explicit.length > 0) {
    return explicit;
  }

  const single = Math.floor(venue.aisle ?? 0);
  return single > 0 && single < columns ? [single] : [];
}

/**
 * Computes horizontal row cross-aisles (`rowSpacers`) for deeper lecture halls.
 */
export function resolveRowSpacers(venue: VenueConfig): number[] {
  if (venue.type !== 'lecture_hall') return [];
  const rows = Math.max(1, Math.floor(venue.row || 6));
  if (rows >= 8) {
    return [Math.floor(rows / 2)];
  }
  return [];
}

export function resolveFrontIndicatorLabel(type: VenueType): string {
  return type === 'lecture_hall'
    ? 'LECTERN · FRONT STAGE'
    : 'WHITEBOARD · INVIGILATOR DESK';
}

/**
 * Pure SeatTap selection state machine matching Flutter's `CurrentExamViewModel.toggleSeat`:
 * - 1 occupied seat -> Verify & Remove sheet
 * - 2 seats (at least one occupied) -> Swap sheet
 * - 2 empty seats are disallowed (tapping a second empty seat replaces the first)
 * - Tapping a 3rd seat starts a fresh single-seat selection
 */
export function computeNextSelection(
  currentSelection: readonly string[],
  tappedSeatCode: string,
  occupiedSeatCodes: ReadonlySet<string>,
): string[] {
  const code = tappedSeatCode.trim().toUpperCase();
  if (!code) return [...currentSelection];

  const current = currentSelection.map((s) => s.trim().toUpperCase());
  const existingIdx = current.indexOf(code);
  if (existingIdx !== -1) {
    current.splice(existingIdx, 1);
    return current;
  }

  const tappedOccupied = occupiedSeatCodes.has(code);
  if (current.length === 0) {
    return [code];
  }

  if (current.length === 1) {
    const first = current[0];
    const firstOccupied = occupiedSeatCodes.has(first);
    if (!firstOccupied && !tappedOccupied) {
      return [code];
    }
    return [first, code];
  }

  return [code];
}

export function buildSeatchartOptions(snapshot: SeatMapSnapshot): Options {
  const rows = Math.max(1, Math.floor(snapshot.venue.row || 6));
  const columns = Math.max(1, Math.floor(snapshot.venue.column || 4));
  const columnSpacers = resolveColumnSpacers(snapshot.venue);
  const rowSpacers = resolveRowSpacers(snapshot.venue);

  const bySeat = new Map<string, SeatOccupant>();
  for (const occ of snapshot.occupants) {
    bySeat.set(occ.seatCode.trim().toUpperCase(), occ);
  }

  const buckets: Record<Exclude<SeatVisualTypeKey, 'default'>, SeatIndex[]> = {
    emptyMatch: [],
    occupied: [],
    occupiedVerified: [],
    occupiedMatch: [],
    occupiedVerifiedMatch: [],
    checkedOut: [],
    checkedOutVerified: [],
    checkedOutMatch: [],
    checkedOutVerifiedMatch: [],
  };

  for (let r = 0; r < rows; r += 1) {
    for (let c = 0; c < columns; c += 1) {
      const idx: SeatIndex = { row: r, col: c };
      const code = formatSeatCode(idx);
      const occ = bySeat.get(code);
      const isMatch = matchesSearchQuery(snapshot.searchQuery, code, occ);
      const key = resolveSeatTypeKey(occ, isMatch);
      if (key !== 'default') {
        buckets[key].push(idx);
      }
    }
  }

  const selectedSeats: SeatIndex[] = [];
  for (const raw of snapshot.selectedSeats) {
    const parsed = parseSeatCode(raw);
    if (parsed && parsed.row >= 0 && parsed.row < rows && parsed.col >= 0 && parsed.col < columns) {
      selectedSeats.push(parsed);
    }
  }

  return {
    map: {
      rows,
      columns,
      columnSpacers,
      rowSpacers,
      selectedSeats,
      frontVisible: false,
      indexerRows: {
        visible: true,
        label: (r: number) => seatRowLabel(r),
      },
      indexerColumns: {
        visible: true,
        label: (c: number) => String(c + 1),
      },
      seatLabel: (index: SeatIndex) => formatSeatTileLabel(formatSeatCode(index)),
      seatTypes: {
        default: {
          label: 'Empty',
          price: 0,
          cssClass: 'st-seat-empty',
        },
        emptyMatch: {
          label: 'Empty (Match)',
          price: 0,
          cssClass: 'st-seat-empty st-seat-match',
          seats: buckets.emptyMatch,
        },
        occupied: {
          label: 'Occupied',
          price: 0,
          cssClass: 'st-seat-occupied',
          seats: buckets.occupied,
        },
        occupiedVerified: {
          label: 'Occupied (Verified)',
          price: 0,
          cssClass: 'st-seat-occupied st-seat-verified',
          seats: buckets.occupiedVerified,
        },
        occupiedMatch: {
          label: 'Occupied (Match)',
          price: 0,
          cssClass: 'st-seat-occupied st-seat-match',
          seats: buckets.occupiedMatch,
        },
        occupiedVerifiedMatch: {
          label: 'Occupied (Verified Match)',
          price: 0,
          cssClass: 'st-seat-occupied st-seat-verified st-seat-match',
          seats: buckets.occupiedVerifiedMatch,
        },
        checkedOut: {
          label: 'Checked Out',
          price: 0,
          cssClass: 'st-seat-checkedout',
          seats: buckets.checkedOut,
        },
        checkedOutVerified: {
          label: 'Checked Out (Verified)',
          price: 0,
          cssClass: 'st-seat-checkedout st-seat-verified',
          seats: buckets.checkedOutVerified,
        },
        checkedOutMatch: {
          label: 'Checked Out (Match)',
          price: 0,
          cssClass: 'st-seat-checkedout st-seat-match',
          seats: buckets.checkedOutMatch,
        },
        checkedOutVerifiedMatch: {
          label: 'Checked Out (Verified Match)',
          price: 0,
          cssClass: 'st-seat-checkedout st-seat-verified st-seat-match',
          seats: buckets.checkedOutVerifiedMatch,
        },
      },
    },
    cart: {
      visible: false,
    },
    legendVisible: false,
  };
}

export interface SeatMapViewModelCallbacks {
  onSeatTap?: (seatCode: string) => void;
  onSelectionChanged?: (selectedSeats: string[]) => void;
}

export class SeatMapViewModel {
  private snapshot: SeatMapSnapshot = {
    venue: {
      building: 'N28A',
      hall: 'Exam Hall A',
      type: 'classroom',
      row: 6,
      column: 4,
      aisle: 2,
      aisles: [2],
    },
    occupants: [],
    selectedSeats: [],
    searchQuery: '',
  };

  private readonly callbacks: SeatMapViewModelCallbacks;

  constructor(callbacks: SeatMapViewModelCallbacks = {}) {
    this.callbacks = callbacks;
  }

  getSnapshot(): SeatMapSnapshot {
    return this.snapshot;
  }

  setSnapshot(next: SeatMapSnapshot): SeatMapSnapshot {
    const row = Math.max(1, Math.floor(next.venue?.row || 6));
    const column = Math.max(1, Math.floor(next.venue?.column || 4));
    const hall = next.venue?.hall ?? '';
    const type = normalizeVenueType(next.venue?.type, { hall, row, column });
    const parsedAisles = parseAisles(next.venue?.aisles ?? next.venue?.aisle, column);
    const aisle =
      parsedAisles.length > 0
        ? parsedAisles[0]
        : Math.max(0, Math.min(column, Math.floor(next.venue?.aisle ?? 0)));

    this.snapshot = {
      venue: {
        building: next.venue?.building ?? '',
        hall,
        type,
        row,
        column,
        aisle,
        aisles: parsedAisles,
      },
      occupants: Array.isArray(next.occupants) ? [...next.occupants] : [],
      selectedSeats: Array.isArray(next.selectedSeats)
        ? next.selectedSeats.map((s) => s.trim().toUpperCase()).filter(Boolean)
        : [],
      searchQuery: (next.searchQuery ?? '').trim(),
    };
    return this.snapshot;
  }

  handleUserSeatTap(seatCode: string): SeatMapSnapshot {
    const occupiedSet = new Set(
      this.snapshot.occupants.map((o) => o.seatCode.trim().toUpperCase()),
    );
    const nextSelected = computeNextSelection(
      this.snapshot.selectedSeats,
      seatCode,
      occupiedSet,
    );
    this.snapshot = {
      ...this.snapshot,
      selectedSeats: nextSelected,
    };
    this.callbacks.onSeatTap?.(seatCode);
    this.callbacks.onSelectionChanged?.(nextSelected);
    return this.snapshot;
  }

  shouldShowEmptySeatHelper(): string | null {
    if (this.snapshot.selectedSeats.length !== 1) return null;
    const only = this.snapshot.selectedSeats[0];
    const isOccupied = this.snapshot.occupants.some(
      (o) => o.seatCode.trim().toUpperCase() === only,
    );
    return isOccupied ? null : only;
  }
}
