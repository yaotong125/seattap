import { describe, expect, it, vi } from 'vitest';
import {
  formatSeatCode,
  matchesSearchQuery,
  normalizeVenueType,
  parseAisles,
  parseSeatCode,
  seatRowLabel,
  type SeatMapSnapshot,
} from '../src/model/seatmap_types';
import {
  buildSeatchartOptions,
  computeNextSelection,
  formatSeatTileLabel,
  resolveColumnSpacers,
  resolveFrontIndicatorLabel,
  resolveRowSpacers,
  resolveSeatTypeKey,
  SeatMapViewModel,
} from '../src/viewmodel/seatmap_viewmodel';
import { SeatMapView } from '../src/view/seatmap_view';
import { buildSeededLectureHallSnapshot } from '../src/model/firebase_seatmap_source';
import {
  clampViewportTransform,
  computeFitTransform,
  isTransformAtDefault,
  zoomAroundPoint,
} from '../src/viewmodel/seatmap_zoom_math';

const classroomSnapshot: SeatMapSnapshot = {
  venue: {
    building: 'N28A',
    hall: 'Exam Hall A',
    type: 'classroom',
    row: 6,
    column: 4,
    aisle: 2,
    aisles: [2],
  },
  occupants: [
    {
      seatCode: 'A1',
      matricId: '2210104',
      studentName: 'Farah Nabila',
      firstName: 'Farah',
      section: '01',
      isCheckedOut: false,
      isVerified: true,
    },
    {
      seatCode: 'B2',
      matricId: '2210482',
      studentName: 'Aina Sofea',
      firstName: 'Aina',
      section: '01',
      isCheckedOut: false,
      isVerified: false,
    },
    {
      seatCode: 'C1',
      matricId: '2210508',
      studentName: 'Siti Hajar',
      firstName: 'Siti',
      section: '02',
      isCheckedOut: true,
      isVerified: true,
    },
  ],
  selectedSeats: [],
  searchQuery: '',
};

describe('Seat coordinate, venue type & search domain utilities', () => {
  it('converts 0-based row indices into alphabetic labels including multi-letter rows', () => {
    expect(seatRowLabel(0)).toBe('A');
    expect(seatRowLabel(5)).toBe('F');
    expect(seatRowLabel(25)).toBe('Z');
    expect(seatRowLabel(26)).toBe('AA');
  });

  it('round-trips seat codes and Seatchart SeatIndex coordinates', () => {
    expect(formatSeatCode({ row: 1, col: 1 })).toBe('B2');
    expect(parseSeatCode('B2')).toEqual({ row: 1, col: 1 });
    expect(parseSeatCode('aa12')).toEqual({ row: 26, col: 11 });
    expect(parseSeatCode('invalid')).toBeNull();
  });

  it('normalizes classroom and lecture hall venue types with smart fallback inference', () => {
    expect(normalizeVenueType('classroom')).toBe('classroom');
    expect(normalizeVenueType('lecture hall')).toBe('lecture_hall');
    expect(normalizeVenueType('lecture_hall')).toBe('lecture_hall');
    expect(normalizeVenueType('lectureHall')).toBe('lecture_hall');
    expect(normalizeVenueType(undefined, { hall: 'DK 1', row: 6, column: 4 })).toBe('lecture_hall');
    expect(normalizeVenueType(undefined, { hall: 'Room 101', row: 6, column: 8 })).toBe('lecture_hall');
    expect(normalizeVenueType(undefined, { hall: 'MPK 1', row: 6, column: 4 })).toBe('classroom');
  });

  it('parses single and multi-aisle definitions cleanly', () => {
    expect(parseAisles(2, 4)).toEqual([2]);
    expect(parseAisles([2, 6], 8)).toEqual([2, 6]);
    expect(parseAisles('2,6', 8)).toEqual([2, 6]);
    expect(parseAisles([0, 8], 8)).toEqual([]);
  });

  it('matches search queries by seat code, student name, or matric ID', () => {
    const occ = classroomSnapshot.occupants[1]; // B2 Aina Sofea 2210482
    expect(matchesSearchQuery('b2', 'B2', occ)).toBe(true);
    expect(matchesSearchQuery('aina', 'B2', occ)).toBe(true);
    expect(matchesSearchQuery('2210482', 'B2', occ)).toBe(true);
    expect(matchesSearchQuery('9999', 'B2', occ)).toBe(false);
    expect(matchesSearchQuery('', 'B2', occ)).toBe(false);
    expect(matchesSearchQuery('b4', 'B4', undefined)).toBe(true);
    expect(matchesSearchQuery('aina', 'B4', undefined)).toBe(false);
  });

  it('formats seat tile labels with ONLY seat codes (never student names)', () => {
    expect(formatSeatTileLabel('a1')).toBe('A1');
    expect(formatSeatTileLabel(' B2 ')).toBe('B2');
  });
});

describe('SeatTap selection state machine (computeNextSelection)', () => {
  const occupiedSet = new Set(['A1', 'B2', 'C1']);

  it('selects and deselects a single seat', () => {
    const s1 = computeNextSelection([], 'B2', occupiedSet);
    expect(s1).toEqual(['B2']);
    const s2 = computeNextSelection(s1, 'B2', occupiedSet);
    expect(s2).toEqual([]);
  });

  it('prevents two empty seats from entering swap mode by replacing the first empty seat', () => {
    const s1 = computeNextSelection([], 'B4', occupiedSet);
    expect(s1).toEqual(['B4']);
    const s2 = computeNextSelection(s1, 'D4', occupiedSet);
    expect(s2).toEqual(['D4']);
  });

  it('allows pairing an empty seat with an occupied seat for moving a student', () => {
    const s1 = computeNextSelection([], 'B4', occupiedSet);
    const s2 = computeNextSelection(s1, 'B2', occupiedSet);
    expect(s2).toEqual(['B4', 'B2']);
  });

  it('starts a fresh selection when a third seat is tapped', () => {
    const s = computeNextSelection(['A1', 'B2'], 'C1', occupiedSet);
    expect(s).toEqual(['C1']);
  });
});

describe('Classroom & Lecture Hall Seatchart layouts and DOM integration', () => {
  it('builds classroom layout with single center aisle and no row spacer', () => {
    const options = buildSeatchartOptions({
      ...classroomSnapshot,
      selectedSeats: ['B2'],
      searchQuery: 'farah',
    });

    expect(options.map.rows).toBe(6);
    expect(options.map.columns).toBe(4);
    expect(options.map.columnSpacers).toEqual([2]);
    expect(options.map.rowSpacers).toEqual([]);
    expect(options.map.selectedSeats).toEqual([{ row: 1, col: 1 }]);
    expect(resolveFrontIndicatorLabel('classroom')).toContain('WHITEBOARD');
    expect(resolveSeatTypeKey(classroomSnapshot.occupants[0], true)).toBe('occupiedVerifiedMatch');
    expect(resolveSeatTypeKey(classroomSnapshot.occupants[2], false)).toBe('checkedOutVerified');
    expect(resolveSeatTypeKey(undefined, false)).toBe('default');
  });

  it('builds lecture hall layout with 3-wing multi-aisles and mid-hall cross walkway', () => {
    const lectureSnap = buildSeededLectureHallSnapshot();
    expect(resolveColumnSpacers(lectureSnap.venue)).toEqual([2, 6]);
    expect(resolveRowSpacers(lectureSnap.venue)).toEqual([4]);
    expect(resolveFrontIndicatorLabel('lecture_hall')).toContain('LECTERN');

    const options = buildSeatchartOptions(lectureSnap);
    expect(options.map.rows).toBe(8);
    expect(options.map.columns).toBe(8);
    expect(options.map.columnSpacers).toEqual([2, 6]);
    expect(options.map.rowSpacers).toEqual([4]);
  });

  it('renders cinema chair seats WITHOUT student names and switches cleanly between classroom & lecture hall', () => {
    document.body.innerHTML = `
      <main id="seatmap-shell" data-venue-type="classroom">
        <span id="venue-type-badge"></span>
        <div id="front-stage" data-venue-type="classroom">
          <div id="front-stage-label"></div>
        </div>
        <div id="helper-banner" hidden></div>
        <div id="seatchart-mount"></div>
      </main>
    `;

    const shellEl = document.getElementById('seatmap-shell')!;
    const venueBadgeEl = document.getElementById('venue-type-badge')!;
    const frontStageEl = document.getElementById('front-stage')!;
    const frontLabelEl = document.getElementById('front-stage-label')!;
    const banner = document.getElementById('helper-banner')!;
    const mount = document.getElementById('seatchart-mount')!;
    const onSelectionChanged = vi.fn();
    const onSeatTap = vi.fn();

    const vm = new SeatMapViewModel({ onSelectionChanged, onSeatTap });
    const view = new SeatMapView(
      {
        shellEl,
        mountEl: mount,
        helperBannerEl: banner,
        venueBadgeEl,
        frontStageEl,
        frontLabelEl,
      },
      vm,
    );

    view.render(classroomSnapshot);

    const classroomSeats = mount.querySelectorAll('.sc-seat');
    expect(classroomSeats.length).toBe(24);
    // Index 0 -> A1 (verified, occupied) — displays ONLY seat code, never student name!
    expect(classroomSeats[0].textContent).toBe('A1');
    expect(classroomSeats[0].textContent).not.toContain('Farah');
    expect(classroomSeats[1].textContent).toBe('A2');
    expect(classroomSeats[1].textContent).not.toContain('Empty');
    expect(classroomSeats[0].classList.contains('st-seat-verified')).toBe(true);
    expect(shellEl.dataset.venueType).toBe('classroom');
    expect(venueBadgeEl.textContent).toBe('Classroom');

    // Click seat B2 (row 1, col 1 -> index 5)
    (classroomSeats[5] as HTMLElement).click();
    expect(onSeatTap).toHaveBeenCalledWith('B2');
    expect(onSelectionChanged).toHaveBeenCalledWith(['B2']);
    expect(classroomSeats[5].classList.contains('sc-seat-selected')).toBe(true);

    // Click empty seat A2 -> shows helper banner
    view.render({ ...classroomSnapshot, selectedSeats: ['A2'] });
    expect(banner.hidden).toBe(false);
    expect(banner.textContent).toContain('A2');

    // Render lecture hall layout -> remounts with 64 seats, 2 column aisles, 1 row walkway
    view.render(buildSeededLectureHallSnapshot());
    expect(shellEl.dataset.venueType).toBe('lecture_hall');
    expect(venueBadgeEl.textContent).toBe('Lecture Hall');
    expect(frontLabelEl.textContent).toContain('LECTERN');
    expect(mount.querySelectorAll('.sc-seat').length).toBe(64);
    expect(mount.querySelectorAll('.sc-seats-container > .sc-spacer').length).toBe(1);
  });
});

describe('Custom zoom, auto-fit anti-trimming math & Reset View Smart Reveal', () => {
  it('auto-fits wide lecture hall inside narrow mobile viewport with zero left/right trimming', () => {
    const metrics = {
      viewportWidth: 360,
      viewportHeight: 560,
      contentWidth: 440,
      contentHeight: 420,
    };
    const fit = computeFitTransform(metrics);
    expect(fit.scale).toBeLessThan(1);
    expect(fit.tx).toBeGreaterThanOrEqual(0);
    expect(fit.tx + metrics.contentWidth * fit.scale).toBeLessThanOrEqual(metrics.viewportWidth + 0.01);
  });

  it('centers narrow classroom layout at 1.0 scale without upscaling', () => {
    const metrics = {
      viewportWidth: 390,
      viewportHeight: 600,
      contentWidth: 250,
      contentHeight: 340,
    };
    const fit = computeFitTransform(metrics);
    expect(fit.scale).toBe(1);
    expect(fit.tx).toBe(70);
    expect(isTransformAtDefault(fit, fit)).toBe(true);
  });

  it('zooms smoothly around focal point and clamps scale and pan within bounds', () => {
    const metrics = {
      viewportWidth: 360,
      viewportHeight: 560,
      contentWidth: 440,
      contentHeight: 420,
    };
    const fit = computeFitTransform(metrics);
    const zoomed = zoomAroundPoint(fit, 1.8, 180, 200, metrics, fit);
    expect(zoomed.scale).toBeCloseTo(1.8, 2);
    expect(isTransformAtDefault(zoomed, fit)).toBe(false);

    const overZoomed = zoomAroundPoint(fit, 20, 180, 200, metrics, fit);
    expect(overZoomed.scale).toBeLessThanOrEqual(3);

    const farPanned = clampViewportTransform({ scale: 1.8, tx: 5000, ty: 5000 }, metrics, fit);
    expect(farPanned.tx).toBeLessThanOrEqual(20);
    expect(farPanned.ty).toBeLessThanOrEqual(30);
  });

  it('reveals Reset View button on zoom and hides it again after resetView()', () => {
    document.body.innerHTML = `
      <main id="seatmap-shell" data-venue-type="lecture_hall">
        <span id="venue-type-badge"></span>
        <div id="front-stage" data-venue-type="lecture_hall">
          <div id="front-stage-label"></div>
        </div>
        <div id="helper-banner" hidden></div>
        <div id="chart-viewport">
          <div id="zoom-stage">
            <div id="seatchart-mount"></div>
          </div>
          <button id="reset-view-btn" type="button" class="st-reset-view-btn"></button>
        </div>
      </main>
    `;

    const viewportEl = document.getElementById('chart-viewport')!;
    const stageEl = document.getElementById('zoom-stage')!;
    const mountEl = document.getElementById('seatchart-mount')!;
    const resetButtonEl = document.getElementById('reset-view-btn') as HTMLButtonElement;

    Object.defineProperty(viewportEl, 'clientWidth', { value: 360, configurable: true });
    Object.defineProperty(viewportEl, 'clientHeight', { value: 540, configurable: true });
    Object.defineProperty(mountEl, 'scrollWidth', { value: 440, configurable: true });
    Object.defineProperty(mountEl, 'scrollHeight', { value: 420, configurable: true });

    const onViewportChanged = vi.fn();
    const vm = new SeatMapViewModel();
    const view = new SeatMapView(
      {
        shellEl: document.getElementById('seatmap-shell'),
        mountEl,
        helperBannerEl: document.getElementById('helper-banner')!,
        venueBadgeEl: document.getElementById('venue-type-badge'),
        frontStageEl: document.getElementById('front-stage'),
        frontLabelEl: document.getElementById('front-stage-label'),
        viewportEl,
        stageEl,
        resetButtonEl,
      },
      vm,
      { onViewportChanged },
    );

    view.render(buildSeededLectureHallSnapshot());
    expect(resetButtonEl.classList.contains('is-visible')).toBe(false);

    // Zoom in via wheel -> Reset View button becomes visible
    viewportEl.dispatchEvent(new WheelEvent('wheel', { deltaY: -120, clientX: 180, clientY: 200 }));
    expect(resetButtonEl.classList.contains('is-visible')).toBe(true);
    expect(onViewportChanged).toHaveBeenCalledWith(false, expect.any(Number));

    // Click Reset View -> button hides again
    resetButtonEl.click();
    expect(resetButtonEl.classList.contains('is-visible')).toBe(false);
    expect(onViewportChanged).toHaveBeenCalledWith(true, expect.any(Number));
  });
});
