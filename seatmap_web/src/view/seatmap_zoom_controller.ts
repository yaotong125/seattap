import type { ViewportTransform } from '../model/seatmap_types';
import {
  clampViewportTransform,
  computeFitTransform,
  isTransformAtDefault,
  zoomAroundPoint,
  type ViewportMetrics,
} from '../viewmodel/seatmap_zoom_math';

export interface SeatMapZoomControllerOptions {
  viewportEl: HTMLElement;
  stageEl: HTMLElement;
  contentEl: HTMLElement;
  resetButtonEl: HTMLButtonElement | null;
  onViewportChanged?: (isDefaultView: boolean, scale: number) => void;
}

const TAP_SLOP_PX = 6;

/**
 * Custom pan & pinch-to-zoom controller for the WebView seat-map canvas.
 *
 * - Auto-fits wide venues (e.g. 8-column Lecture Halls) to viewport width with zero trimming.
 * - Supports 1-finger pan, 2-finger focal-point pinch zoom, mouse drag & wheel zoom,
 *   and double-tap canvas zoom/reset without interfering with seat clicks.
 * - Drives Option A (Smart Reveal) for the Reset View floating icon button.
 */
export class SeatMapZoomController {
  private readonly viewportEl: HTMLElement;
  private readonly stageEl: HTMLElement;
  private readonly contentEl: HTMLElement;
  private readonly resetButtonEl: HTMLButtonElement | null;
  private readonly onViewportChanged?: (isDefaultView: boolean, scale: number) => void;

  private fit: ViewportTransform = { scale: 1, tx: 0, ty: 10 };
  private current: ViewportTransform = { scale: 1, tx: 0, ty: 10 };
  private isDefaultView = true;

  // Touch state
  private touchMode: 'none' | 'pan' | 'pinch' = 'none';
  private dragStartX = 0;
  private dragStartY = 0;
  private dragOriginTx = 0;
  private dragOriginTy = 0;
  private didDrag = false;
  private suppressClickUntil = 0;

  // Pinch state
  private pinchStartDist = 0;
  private pinchStartScale = 1;
  private pinchContentX = 0;
  private pinchContentY = 0;

  // Double-tap tracking (on empty canvas background)
  private lastTapTime = 0;
  private lastTapX = 0;
  private lastTapY = 0;

  // Mouse drag state (for standalone desktop preview)
  private mouseDragging = false;
  private mouseStartX = 0;
  private mouseStartY = 0;
  private mouseOriginTx = 0;
  private mouseOriginTy = 0;

  private resizeObserver: ResizeObserver | null = null;

  constructor(options: SeatMapZoomControllerOptions) {
    this.viewportEl = options.viewportEl;
    this.stageEl = options.stageEl;
    this.contentEl = options.contentEl;
    this.resetButtonEl = options.resetButtonEl;
    this.onViewportChanged = options.onViewportChanged;

    this.bindEvents();
    this.syncResetButtonVisibility(true);
  }

  private getMetrics(): ViewportMetrics {
    const vw = this.viewportEl.clientWidth || window.innerWidth || 360;
    const vh = this.viewportEl.clientHeight || window.innerHeight || 480;
    const cw = this.contentEl.scrollWidth || this.contentEl.offsetWidth || 1;
    const ch = this.contentEl.scrollHeight || this.contentEl.offsetHeight || 1;
    return {
      viewportWidth: vw,
      viewportHeight: vh,
      contentWidth: cw,
      contentHeight: ch,
    };
  }

  /**
   * Measures the rendered seat chart and fits it cleanly inside the viewport.
   */
  fitToViewport(animate = false): void {
    const metrics = this.getMetrics();
    if (metrics.contentWidth <= 1 || metrics.viewportWidth <= 1) return;
    this.fit = computeFitTransform(metrics);
    this.applyTransform(this.fit, animate);
  }

  /**
   * Smoothly animates back to the computed default fitted view.
   */
  resetView(): void {
    this.fitToViewport(true);
  }

  getTransform(): ViewportTransform {
    return { ...this.current };
  }

  getIsDefaultView(): boolean {
    return this.isDefaultView;
  }

  private applyTransform(next: ViewportTransform, animate: boolean): void {
    this.current = next;
    this.stageEl.classList.toggle('is-animating', animate);
    this.stageEl.style.transform = `translate3d(${next.tx.toFixed(2)}px, ${next.ty.toFixed(2)}px, 0) scale(${next.scale.toFixed(4)})`;

    const nextDefault = isTransformAtDefault(this.current, this.fit);
    if (nextDefault !== this.isDefaultView) {
      this.isDefaultView = nextDefault;
      this.syncResetButtonVisibility(this.isDefaultView);
      this.onViewportChanged?.(this.isDefaultView, Number(this.current.scale.toFixed(3)));
    }
  }

  private syncResetButtonVisibility(isDefault: boolean): void {
    if (!this.resetButtonEl) return;
    this.resetButtonEl.classList.toggle('is-visible', !isDefault);
    this.resetButtonEl.setAttribute('aria-hidden', String(isDefault));
    this.resetButtonEl.tabIndex = isDefault ? -1 : 0;
  }

  private getViewportPoint(clientX: number, clientY: number): { x: number; y: number } {
    const rect = this.viewportEl.getBoundingClientRect();
    return {
      x: clientX - rect.left,
      y: clientY - rect.top,
    };
  }

  private isInsideResetButton(target: EventTarget | null): boolean {
    return Boolean(
      this.resetButtonEl &&
        target instanceof Node &&
        (target === this.resetButtonEl || this.resetButtonEl.contains(target)),
    );
  }

  private readonly handleResetClick = (e: MouseEvent): void => {
    e.stopPropagation();
    this.resetView();
  };

  private readonly handleViewportClickCapture = (e: MouseEvent): void => {
    if (Date.now() < this.suppressClickUntil && !this.isInsideResetButton(e.target)) {
      e.preventDefault();
      e.stopPropagation();
    }
  };

  private bindEvents(): void {
    this.resetButtonEl?.addEventListener('click', this.handleResetClick);

    // Suppress accidental seat taps right after panning or pinching.
    this.viewportEl.addEventListener('click', this.handleViewportClickCapture, true);

    this.viewportEl.addEventListener('touchstart', this.handleTouchStart, { passive: false });
    this.viewportEl.addEventListener('touchmove', this.handleTouchMove, { passive: false });
    this.viewportEl.addEventListener('touchend', this.handleTouchEnd, { passive: false });
    this.viewportEl.addEventListener('touchcancel', this.handleTouchEnd, { passive: false });

    this.viewportEl.addEventListener('wheel', this.handleWheel, { passive: false });
    this.viewportEl.addEventListener('mousedown', this.handleMouseDown);
    window.addEventListener('mousemove', this.handleMouseMove);
    window.addEventListener('mouseup', this.handleMouseUp);

    if (typeof ResizeObserver !== 'undefined') {
      this.resizeObserver = new ResizeObserver(() => {
        const wasDefault = this.isDefaultView;
        const metrics = this.getMetrics();
        if (metrics.contentWidth <= 1 || metrics.viewportWidth <= 1) return;
        this.fit = computeFitTransform(metrics);
        if (wasDefault) {
          this.applyTransform(this.fit, false);
        } else {
          this.applyTransform(clampViewportTransform(this.current, metrics, this.fit), false);
        }
      });
      this.resizeObserver.observe(this.viewportEl);
    }
  }

  private readonly handleTouchStart = (e: TouchEvent): void => {
    if (this.isInsideResetButton(e.target)) return;

    if (e.touches.length === 1) {
      const t = e.touches[0];
      this.touchMode = 'pan';
      this.dragStartX = t.clientX;
      this.dragStartY = t.clientY;
      this.dragOriginTx = this.current.tx;
      this.dragOriginTy = this.current.ty;
      this.didDrag = false;
    } else if (e.touches.length >= 2) {
      e.preventDefault();
      this.startPinch(e.touches[0], e.touches[1]);
    }
  };

  private startPinch(t1: Touch, t2: Touch): void {
    this.touchMode = 'pinch';
    this.didDrag = true;
    const dx = t2.clientX - t1.clientX;
    const dy = t2.clientY - t1.clientY;
    this.pinchStartDist = Math.max(10, Math.hypot(dx, dy));
    this.pinchStartScale = this.current.scale;

    const mid = this.getViewportPoint((t1.clientX + t2.clientX) / 2, (t1.clientY + t2.clientY) / 2);
    const safeScale = this.current.scale > 0 ? this.current.scale : 1;
    this.pinchContentX = (mid.x - this.current.tx) / safeScale;
    this.pinchContentY = (mid.y - this.current.ty) / safeScale;
  }

  private readonly handleTouchMove = (e: TouchEvent): void => {
    if (this.touchMode === 'none') return;

    if (e.touches.length >= 2) {
      e.preventDefault();
      const t1 = e.touches[0];
      const t2 = e.touches[1];
      if (this.touchMode !== 'pinch') {
        this.startPinch(t1, t2);
        return;
      }

      const dist = Math.max(10, Math.hypot(t2.clientX - t1.clientX, t2.clientY - t1.clientY));
      const scaleFactor = dist / this.pinchStartDist;
      const desiredScale = this.pinchStartScale * scaleFactor;
      const mid = this.getViewportPoint(
        (t1.clientX + t2.clientX) / 2,
        (t1.clientY + t2.clientY) / 2,
      );

      const metrics = this.getMetrics();
      // Keep the grabbed content point under the live midpoint (supports simultaneous pinch + pan)
      const zoomed = zoomAroundPoint(
        {
          scale: this.pinchStartScale,
          tx: mid.x - this.pinchContentX * this.pinchStartScale,
          ty: mid.y - this.pinchContentY * this.pinchStartScale,
        },
        desiredScale,
        mid.x,
        mid.y,
        metrics,
        this.fit,
      );
      this.applyTransform(zoomed, false);
      return;
    }

    if (this.touchMode === 'pan' && e.touches.length === 1) {
      const t = e.touches[0];
      const dx = t.clientX - this.dragStartX;
      const dy = t.clientY - this.dragStartY;
      if (!this.didDrag && Math.hypot(dx, dy) > TAP_SLOP_PX) {
        this.didDrag = true;
      }
      if (!this.didDrag) return;

      e.preventDefault();
      const metrics = this.getMetrics();
      const clamped = clampViewportTransform(
        {
          scale: this.current.scale,
          tx: this.dragOriginTx + dx,
          ty: this.dragOriginTy + dy,
        },
        metrics,
        this.fit,
      );
      this.applyTransform(clamped, false);
    }
  };

  private readonly handleTouchEnd = (e: TouchEvent): void => {
    if (e.touches.length === 1 && this.touchMode === 'pinch') {
      // Seamlessly hand off remaining finger to pan without jumping.
      const t = e.touches[0];
      this.touchMode = 'pan';
      this.dragStartX = t.clientX;
      this.dragStartY = t.clientY;
      this.dragOriginTx = this.current.tx;
      this.dragOriginTy = this.current.ty;
      this.didDrag = true;
      return;
    }

    if (e.touches.length === 0) {
      if (this.didDrag) {
        this.suppressClickUntil = Date.now() + 260;
      } else if (
        e.changedTouches.length === 1 &&
        !(e.target instanceof Element && e.target.closest('.sc-seat')) &&
        !this.isInsideResetButton(e.target)
      ) {
        const t = e.changedTouches[0];
        const now = Date.now();
        if (
          now - this.lastTapTime < 280 &&
          Math.hypot(t.clientX - this.lastTapX, t.clientY - this.lastTapY) < 28
        ) {
          this.lastTapTime = 0;
          if (!this.isDefaultView) {
            this.resetView();
          } else {
            const pt = this.getViewportPoint(t.clientX, t.clientY);
            const metrics = this.getMetrics();
            const targetScale = Math.min(2.2, Math.max(1.5, this.fit.scale * 1.8));
            this.applyTransform(
              zoomAroundPoint(this.current, targetScale, pt.x, pt.y, metrics, this.fit),
              true,
            );
          }
        } else {
          this.lastTapTime = now;
          this.lastTapX = t.clientX;
          this.lastTapY = t.clientY;
        }
      }
      this.touchMode = 'none';
      this.didDrag = false;
    }
  };

  private readonly handleWheel = (e: WheelEvent): void => {
    e.preventDefault();
    const pt = this.getViewportPoint(e.clientX, e.clientY);
    const metrics = this.getMetrics();
    const factor = e.deltaY < 0 ? 1.12 : 1 / 1.12;
    const next = zoomAroundPoint(
      this.current,
      this.current.scale * factor,
      pt.x,
      pt.y,
      metrics,
      this.fit,
    );
    this.applyTransform(next, false);
  };

  private readonly handleMouseDown = (e: MouseEvent): void => {
    if (e.button !== 0 || this.isInsideResetButton(e.target)) return;
    this.mouseDragging = true;
    this.didDrag = false;
    this.mouseStartX = e.clientX;
    this.mouseStartY = e.clientY;
    this.mouseOriginTx = this.current.tx;
    this.mouseOriginTy = this.current.ty;
  };

  private readonly handleMouseMove = (e: MouseEvent): void => {
    if (!this.mouseDragging) return;
    const dx = e.clientX - this.mouseStartX;
    const dy = e.clientY - this.mouseStartY;
    if (!this.didDrag && Math.hypot(dx, dy) > TAP_SLOP_PX) {
      this.didDrag = true;
    }
    if (!this.didDrag) return;
    const metrics = this.getMetrics();
    const next = clampViewportTransform(
      {
        scale: this.current.scale,
        tx: this.mouseOriginTx + dx,
        ty: this.mouseOriginTy + dy,
      },
      metrics,
      this.fit,
    );
    this.applyTransform(next, false);
  };

  private readonly handleMouseUp = (): void => {
    if (!this.mouseDragging) return;
    this.mouseDragging = false;
    if (this.didDrag) {
      this.suppressClickUntil = Date.now() + 200;
    }
    this.didDrag = false;
  };

  dispose(): void {
    this.resizeObserver?.disconnect();
    this.resetButtonEl?.removeEventListener('click', this.handleResetClick);
    this.viewportEl.removeEventListener('click', this.handleViewportClickCapture, true);
    this.viewportEl.removeEventListener('touchstart', this.handleTouchStart);
    this.viewportEl.removeEventListener('touchmove', this.handleTouchMove);
    this.viewportEl.removeEventListener('touchend', this.handleTouchEnd);
    this.viewportEl.removeEventListener('touchcancel', this.handleTouchEnd);
    this.viewportEl.removeEventListener('wheel', this.handleWheel);
    this.viewportEl.removeEventListener('mousedown', this.handleMouseDown);
    window.removeEventListener('mousemove', this.handleMouseMove);
    window.removeEventListener('mouseup', this.handleMouseUp);
  }
}
