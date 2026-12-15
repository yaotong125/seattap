import './view/seatchart_minimal.css';
import {
  buildSeededDemoSnapshot,
  subscribeFirestoreExamSeatMap,
} from './model/firebase_seatmap_source';
import {
  normalizeVenueType,
  parseAisles,
  type BridgeOutgoingEvent,
  type SeatMapSnapshot,
  type VenueType,
} from './model/seatmap_types';
import { SeatMapViewModel } from './viewmodel/seatmap_viewmodel';
import { SeatMapView } from './view/seatmap_view';

function postBridgeEvent(event: BridgeOutgoingEvent): void {
  const serialized = JSON.stringify(event);
  if (window.SeatTapChannel && typeof window.SeatTapChannel.postMessage === 'function') {
    window.SeatTapChannel.postMessage(serialized);
  } else if (window.parent && window.parent !== window) {
    window.parent.postMessage(serialized, '*');
  }
}

function bootstrap(): void {
  const shellEl = document.getElementById('seatmap-shell');
  const mountEl = document.getElementById('seatchart-mount');
  const helperBannerEl = document.getElementById('helper-banner');
  const venueBadgeEl = document.getElementById('venue-type-badge');
  const frontStageEl = document.getElementById('front-stage');
  const frontLabelEl = document.getElementById('front-stage-label');
  const demoSwitcherEl = document.getElementById('demo-type-switcher');
  const viewportEl = document.getElementById('chart-viewport');
  const stageEl = document.getElementById('zoom-stage');
  const resetButtonEl = document.getElementById('reset-view-btn') as HTMLButtonElement | null;

  if (!mountEl || !helperBannerEl) return;

  let bridgeControlled = false;
  let unsubscribeFirestore: (() => void) | null = null;

  const viewModel = new SeatMapViewModel({
    onSeatTap: (seatCode) => {
      postBridgeEvent({ type: 'seatTap', seatCode });
    },
    onSelectionChanged: (selectedSeats) => {
      postBridgeEvent({ type: 'selectionChanged', selectedSeats });
    },
  });

  const view = new SeatMapView(
    {
      shellEl,
      mountEl,
      helperBannerEl,
      venueBadgeEl,
      frontStageEl,
      frontLabelEl,
      viewportEl,
      stageEl,
      resetButtonEl,
    },
    viewModel,
    {
      onViewportChanged: (isDefaultView, scale) => {
        postBridgeEvent({ type: 'viewportChanged', isDefaultView, scale });
      },
    },
  );

  const applyExternalState = (rawPayload: SeatMapSnapshot | string): void => {
    bridgeControlled = true;
    if (demoSwitcherEl) demoSwitcherEl.hidden = true;
    if (unsubscribeFirestore) {
      unsubscribeFirestore();
      unsubscribeFirestore = null;
    }
    const parsed: SeatMapSnapshot =
      typeof rawPayload === 'string' ? (JSON.parse(rawPayload) as SeatMapSnapshot) : rawPayload;
    view.render(parsed);
  };

  window.SeatTapBridge = {
    updateState: applyExternalState,
    resetView: () => view.resetView(),
  };

  window.addEventListener('message', (msg) => {
    if (!msg.data) return;
    try {
      const payload = typeof msg.data === 'string' ? JSON.parse(msg.data) : msg.data;
      if (payload && typeof payload === 'object' && 'venue' in payload && 'occupants' in payload) {
        applyExternalState(payload as SeatMapSnapshot);
      }
    } catch {
      // Ignore unrelated window messages.
    }
  });

  const params = new URLSearchParams(window.location.search);
  const mode = params.get('mode');
  const examId = params.get('examId');
  const requestedType = params.get('type');

  if (mode === 'webview') {
    const rows = Number.parseInt(params.get('rows') ?? '6', 10) || 6;
    const cols = Number.parseInt(params.get('cols') ?? '4', 10) || 4;
    const hall = params.get('hall') ?? '';
    const building = params.get('building') ?? '';
    const venueType = normalizeVenueType(requestedType, { hall, row: rows, column: cols });
    const parsedAisles = parseAisles(
      params.get('aisles') ?? params.get('aisle'),
      cols,
      venueType === 'classroom' ? Math.floor(cols / 2) : undefined,
    );

    view.render({
      venue: {
        building,
        hall,
        type: venueType,
        row: rows,
        column: cols,
        aisle: parsedAisles[0] ?? 0,
        aisles: parsedAisles,
      },
      occupants: [],
      selectedSeats: [],
      searchQuery: '',
    });
  } else if (examId) {
    void subscribeFirestoreExamSeatMap(examId, (venue, occupants) => {
      if (bridgeControlled) return;
      const prev = viewModel.getSnapshot();
      view.render({
        venue,
        occupants,
        selectedSeats: prev.selectedSeats,
        searchQuery: prev.searchQuery,
      });
    }).then((unsub) => {
      if (bridgeControlled) {
        unsub();
      } else {
        unsubscribeFirestore = unsub;
      }
    });
  } else {
    const initialType: VenueType =
      requestedType !== null ? normalizeVenueType(requestedType) : 'classroom';
    const renderDemo = (type: VenueType): void => {
      view.render(buildSeededDemoSnapshot(type));
      if (demoSwitcherEl) {
        const buttons = demoSwitcherEl.querySelectorAll<HTMLButtonElement>('[data-demo-type]');
        buttons.forEach((btn) => {
          btn.setAttribute('aria-pressed', String(btn.dataset.demoType === type));
        });
      }
    };

    if (demoSwitcherEl) {
      demoSwitcherEl.hidden = false;
      demoSwitcherEl.addEventListener('click', (event) => {
        const target = (event.target as HTMLElement | null)?.closest<HTMLButtonElement>(
          '[data-demo-type]',
        );
        if (!target) return;
        const nextType = normalizeVenueType(target.dataset.demoType);
        renderDemo(nextType);
      });
    }
    renderDemo(initialType);
  }

  postBridgeEvent({ type: 'ready' });
}

if (document.readyState === 'loading') {
  document.addEventListener('DOMContentLoaded', bootstrap);
} else {
  bootstrap();
}
