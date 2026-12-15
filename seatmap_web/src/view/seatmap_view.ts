import Seatchart, { type SeatChangeEvent, type SeatIndex } from 'seatchart';
import {
  formatSeatCode,
  formatVenueTypeLabel,
  matchesSearchQuery,
  type SeatMapSnapshot,
  type SeatOccupant,
} from '../model/seatmap_types';
import {
  buildSeatchartOptions,
  formatSeatTileLabel,
  resolveColumnSpacers,
  resolveFrontIndicatorLabel,
  resolveRowSpacers,
  resolveSeatTypeKey,
  type SeatMapViewModel,
} from '../viewmodel/seatmap_viewmodel';
import { SeatMapZoomController } from './seatmap_zoom_controller';

export interface SeatMapViewElements {
  shellEl: HTMLElement | null;
  mountEl: HTMLElement;
  helperBannerEl: HTMLElement;
  venueBadgeEl: HTMLElement | null;
  frontStageEl: HTMLElement | null;
  frontLabelEl: HTMLElement | null;
  viewportEl?: HTMLElement | null;
  stageEl?: HTMLElement | null;
  resetButtonEl?: HTMLButtonElement | null;
}

export interface SeatMapViewCallbacks {
  onViewportChanged?: (isDefaultView: boolean, scale: number) => void;
}

export class SeatMapView {
  private readonly shellEl: HTMLElement | null;
  private readonly mountEl: HTMLElement;
  private readonly helperBannerEl: HTMLElement;
  private readonly venueBadgeEl: HTMLElement | null;
  private readonly frontStageEl: HTMLElement | null;
  private readonly frontLabelEl: HTMLElement | null;
  private readonly viewModel: SeatMapViewModel;
  private readonly zoomController: SeatMapZoomController | null;
  private seatchart: Seatchart | null = null;
  private mountedGeometryKey = '';
  private isApplyingProgrammaticSync = false;

  constructor(
    elements: SeatMapViewElements,
    viewModel: SeatMapViewModel,
    callbacks: SeatMapViewCallbacks = {},
  ) {
    this.shellEl = elements.shellEl;
    this.mountEl = elements.mountEl;
    this.helperBannerEl = elements.helperBannerEl;
    this.venueBadgeEl = elements.venueBadgeEl;
    this.frontStageEl = elements.frontStageEl;
    this.frontLabelEl = elements.frontLabelEl;
    this.viewModel = viewModel;
    this.zoomController =
      elements.viewportEl && elements.stageEl
        ? new SeatMapZoomController({
            viewportEl: elements.viewportEl,
            stageEl: elements.stageEl,
            contentEl: elements.mountEl,
            resetButtonEl: elements.resetButtonEl ?? null,
            onViewportChanged: callbacks.onViewportChanged,
          })
        : null;
  }

  resetView(): void {
    this.zoomController?.resetView();
  }

  render(snapshot: SeatMapSnapshot): void {
    const clean = this.viewModel.setSnapshot(snapshot);
    const colSpacers = resolveColumnSpacers(clean.venue);
    const rowSpacers = resolveRowSpacers(clean.venue);
    const geometryKey = [
      clean.venue.type,
      `${clean.venue.row}x${clean.venue.column}`,
      `c:${colSpacers.join(',')}`,
      `r:${rowSpacers.join(',')}`,
    ].join('|');

    this.applyVenueChrome(clean);

    if (!this.seatchart || this.mountedGeometryKey !== geometryKey) {
      this.mountFreshSeatchart(clean, geometryKey);
    } else {
      this.syncExistingSeatchart(clean);
    }

    this.updateHelperBanner();
  }

  private applyVenueChrome(snapshot: SeatMapSnapshot): void {
    const { type } = snapshot.venue;
    if (this.shellEl) {
      this.shellEl.dataset.venueType = type;
    }
    if (this.venueBadgeEl) {
      this.venueBadgeEl.textContent = formatVenueTypeLabel(type);
    }
    if (this.frontStageEl) {
      this.frontStageEl.dataset.venueType = type;
    }
    if (this.frontLabelEl) {
      this.frontLabelEl.textContent = resolveFrontIndicatorLabel(type);
    }
  }

  private mountFreshSeatchart(snapshot: SeatMapSnapshot, geometryKey: string): void {
    this.mountEl.innerHTML = '';
    const options = buildSeatchartOptions(snapshot);
    this.isApplyingProgrammaticSync = true;
    try {
      const instance = new Seatchart(this.mountEl, options);
      instance.addEventListener('seatchange', (event: SeatChangeEvent) => {
        if (this.isApplyingProgrammaticSync) return;
        const code = formatSeatCode(event.current.index);
        const updated = this.viewModel.handleUserSeatTap(code);
        this.syncExistingSeatchart(updated);
        this.updateHelperBanner();
      });
      this.seatchart = instance;
      this.mountedGeometryKey = geometryKey;
      this.applyAccessibilityLabels(snapshot);
      this.scheduleFitToViewport();
    } finally {
      this.isApplyingProgrammaticSync = false;
    }
  }

  private scheduleFitToViewport(): void {
    const zoom = this.zoomController;
    if (!zoom) return;
    zoom.fitToViewport(false);
    if (typeof requestAnimationFrame === 'function') {
      requestAnimationFrame(() => zoom.fitToViewport(false));
    }
  }

  private syncExistingSeatchart(snapshot: SeatMapSnapshot): void {
    const sc = this.seatchart;
    if (!sc) return;

    const bySeat = new Map<string, SeatOccupant>();
    for (const occ of snapshot.occupants) {
      bySeat.set(occ.seatCode.trim().toUpperCase(), occ);
    }
    const selectedSet = new Set(snapshot.selectedSeats.map((s) => s.trim().toUpperCase()));

    this.isApplyingProgrammaticSync = true;
    try {
      for (let r = 0; r < snapshot.venue.row; r += 1) {
        for (let c = 0; c < snapshot.venue.column; c += 1) {
          const index: SeatIndex = { row: r, col: c };
          const code = formatSeatCode(index);
          const occ = bySeat.get(code);
          const isMatch = matchesSearchQuery(snapshot.searchQuery, code, occ);
          const desiredType = resolveSeatTypeKey(occ, isMatch);
          const desiredState = selectedSet.has(code) ? 'selected' : 'available';
          const desiredLabel = formatSeatTileLabel(code);

          const current = sc.getSeat(index);
          if (
            current.type !== desiredType ||
            current.state !== desiredState ||
            current.label !== desiredLabel
          ) {
            sc.setSeat(index, {
              type: desiredType,
              state: desiredState,
              label: desiredLabel,
            });
          }
        }
      }
      this.applyAccessibilityLabels(snapshot);
    } finally {
      this.isApplyingProgrammaticSync = false;
    }
  }

  private applyAccessibilityLabels(snapshot: SeatMapSnapshot): void {
    const bySeat = new Map<string, SeatOccupant>();
    for (const occ of snapshot.occupants) {
      bySeat.set(occ.seatCode.trim().toUpperCase(), occ);
    }

    const seatNodes = this.mountEl.querySelectorAll<HTMLElement>('.sc-seat');
    let idx = 0;
    for (let r = 0; r < snapshot.venue.row; r += 1) {
      for (let c = 0; c < snapshot.venue.column; c += 1) {
        const el = seatNodes[idx];
        idx += 1;
        if (!el) continue;
        const code = formatSeatCode({ row: r, col: c });
        const occ = bySeat.get(code);
        const status = !occ ? 'Empty' : occ.isCheckedOut ? 'Checked Out' : 'Occupied';
        el.setAttribute('role', 'button');
        el.setAttribute('aria-label', `Seat ${code}, ${status}`);
      }
    }
  }

  private updateHelperBanner(): void {
    const emptyCode = this.viewModel.shouldShowEmptySeatHelper();
    if (!emptyCode) {
      this.helperBannerEl.hidden = true;
      this.helperBannerEl.textContent = '';
      return;
    }
    this.helperBannerEl.hidden = false;
    this.helperBannerEl.textContent = `Empty seat ${emptyCode} selected — tap an occupied seat to move a student here.`;
  }
}
