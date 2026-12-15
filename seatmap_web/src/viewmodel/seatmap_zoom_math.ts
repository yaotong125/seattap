import type { ViewportTransform } from '../model/seatmap_types';

export interface ViewportMetrics {
  viewportWidth: number;
  viewportHeight: number;
  contentWidth: number;
  contentHeight: number;
  paddingX?: number;
  paddingTop?: number;
  paddingBottom?: number;
  bottomClearance?: number;
  maxInitialScale?: number;
}

export interface ZoomLimits {
  minScale: number;
  maxScale: number;
}

const DEFAULT_PADDING_X = 12;
const DEFAULT_PADDING_TOP = 10;
const DEFAULT_PADDING_BOTTOM = 16;
const DEFAULT_BOTTOM_CLEARANCE = 190;
const DEFAULT_MAX_INITIAL_SCALE = 1.0;

function clamp(value: number, min: number, max: number): number {
  if (min > max) return (min + max) / 2;
  return Math.min(max, Math.max(min, value));
}

/**
 * Computes the default fit-to-viewport transform so the full seat chart width
 * (and height when feasible) fits inside the viewport with zero left/right trimming.
 */
export function computeFitTransform(metrics: ViewportMetrics): ViewportTransform {
  const vw = Math.max(1, metrics.viewportWidth);
  const vh = Math.max(1, metrics.viewportHeight);
  const cw = Math.max(1, metrics.contentWidth);
  const ch = Math.max(1, metrics.contentHeight);
  const padX = metrics.paddingX ?? DEFAULT_PADDING_X;
  const padTop = metrics.paddingTop ?? DEFAULT_PADDING_TOP;
  const padBottom = metrics.paddingBottom ?? DEFAULT_PADDING_BOTTOM;
  const maxInitial = metrics.maxInitialScale ?? DEFAULT_MAX_INITIAL_SCALE;

  const availW = Math.max(40, vw - padX * 2);
  const availH = Math.max(80, vh - padTop - padBottom);

  const widthScale = availW / cw;
  const heightScale = availH / ch;

  // Always fit full width without trimming; also fit height when viewport is tall enough
  // so the whole hall is visible at a glance without overly shrinking very tall halls.
  const rawScale =
    vh >= 240 ? Math.min(maxInitial, widthScale, Math.max(heightScale, 0.55)) : Math.min(maxInitial, widthScale);
  const scale = clamp(rawScale, 0.35, maxInitial);

  const scaledW = cw * scale;
  const tx = (vw - scaledW) / 2;
  const ty = padTop;

  return { scale, tx, ty };
}

export function resolveZoomLimits(fitScale: number): ZoomLimits {
  const minScale = Math.min(fitScale * 0.85, 0.5);
  const maxScale = Math.max(2.6, fitScale * 3.0);
  return { minScale, maxScale };
}

/**
 * Clamps scale and translation so the seat map stays reachable inside the viewport
 * while permitting generous bottom scroll clearance above the slide-up action sheet.
 */
export function clampViewportTransform(
  transform: ViewportTransform,
  metrics: ViewportMetrics,
  fit: ViewportTransform,
): ViewportTransform {
  const vw = Math.max(1, metrics.viewportWidth);
  const vh = Math.max(1, metrics.viewportHeight);
  const cw = Math.max(1, metrics.contentWidth);
  const ch = Math.max(1, metrics.contentHeight);
  const padX = metrics.paddingX ?? DEFAULT_PADDING_X;
  const padTop = metrics.paddingTop ?? DEFAULT_PADDING_TOP;
  const bottomClearance = metrics.bottomClearance ?? DEFAULT_BOTTOM_CLEARANCE;

  const { minScale, maxScale } = resolveZoomLimits(fit.scale);
  const scale = clamp(transform.scale, minScale, maxScale);

  const scaledW = cw * scale;
  const scaledH = ch * scale;

  let tx: number;
  if (scaledW <= vw - padX * 2) {
    // Allow slight horizontal drift when zoomed near fit, or keep centered cleanly.
    const centeredX = (vw - scaledW) / 2;
    const slack = Math.max(0, (vw - scaledW) / 2 - padX);
    tx = clamp(transform.tx, centeredX - slack, centeredX + slack);
  } else {
    const minTx = vw - scaledW - padX;
    const maxTx = padX;
    tx = clamp(transform.tx, minTx, maxTx);
  }

  const maxTy = padTop + 16;
  const contentBottomMinTy = vh - scaledH - bottomClearance;
  const minTy = Math.min(padTop, contentBottomMinTy);
  const ty = clamp(transform.ty, minTy, maxTy);

  return { scale, tx, ty };
}

/**
 * Scales the viewport around a focal point `(focalX, focalY)` in viewport coordinates
 * so the seat directly beneath the user's fingers or cursor remains stationary.
 */
export function zoomAroundPoint(
  current: ViewportTransform,
  nextScale: number,
  focalX: number,
  focalY: number,
  metrics: ViewportMetrics,
  fit: ViewportTransform,
): ViewportTransform {
  const { minScale, maxScale } = resolveZoomLimits(fit.scale);
  const clampedScale = clamp(nextScale, minScale, maxScale);
  const safeCurrentScale = current.scale > 0 ? current.scale : 1;

  const contentX = (focalX - current.tx) / safeCurrentScale;
  const contentY = (focalY - current.ty) / safeCurrentScale;

  const rawNext: ViewportTransform = {
    scale: clampedScale,
    tx: focalX - contentX * clampedScale,
    ty: focalY - contentY * clampedScale,
  };

  return clampViewportTransform(rawNext, metrics, fit);
}

/**
 * Returns `true` when the active transform matches the default fitted view within a
 * small perceptual tolerance (used to drive Smart Reveal for the Reset View button).
 */
export function isTransformAtDefault(
  current: ViewportTransform,
  fit: ViewportTransform,
): boolean {
  return (
    Math.abs(current.scale - fit.scale) <= 0.025 &&
    Math.abs(current.tx - fit.tx) <= 5 &&
    Math.abs(current.ty - fit.ty) <= 5
  );
}
