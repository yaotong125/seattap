import { initializeApp, getApps, type FirebaseApp } from 'firebase/app';
import {
  collection,
  doc,
  getDoc,
  getDocs,
  getFirestore,
  limit,
  onSnapshot,
  query,
  where,
  type Unsubscribe,
} from 'firebase/firestore';
import {
  normalizeVenueType,
  parseAisles,
  type SeatMapSnapshot,
  type SeatOccupant,
  type VenueConfig,
  type VenueType,
} from './seatmap_types';

const FIREBASE_CONFIG = {
  apiKey: import.meta.env.VITE_FIREBASE_API_KEY ?? 'AIzaSyBZ1Y9bFnfbb44Nb9ArX7mkb3eUWIZ9IwU',
  authDomain: 'seattap-8a264.firebaseapp.com',
  projectId: 'seattap-8a264',
  storageBucket: 'seattap-8a264.firebasestorage.app',
  messagingSenderId: '505303080948',
  appId: '1:505303080948:android:c6cfaa9f8c852fa041e3a1',
};

function ensureFirebaseApp(): FirebaseApp {
  const existing = getApps();
  if (existing.length > 0) return existing[0];
  return initializeApp(FIREBASE_CONFIG);
}

/**
 * Seeded Classroom demo snapshot (6x4, 1 center aisle) aligned with
 * `InMemoryCurrentExamRepository.seededDemo`.
 */
export function buildSeededClassroomSnapshot(): SeatMapSnapshot {
  const seeds: Array<[string, string, string, string, boolean, boolean]> = [
    ['A1', 'Farah Nabila', '2210104', '01', false, true],
    ['A2', 'Hafiz Rahman', '2210219', '01', false, false],
    ['A3', 'Mei Ling Tan', '2210331', '01', false, true],
    ['A4', 'Arjun Nair', '2210412', '01', false, false],
    ['B1', 'Nurul Iman', '2210455', '01', false, false],
    ['B2', 'Aina Sofea', '2210482', '01', false, false],
    ['B3', 'Daniel Lim', '2210915', '01', false, true],
    ['C1', 'Siti Hajar', '2210508', '02', true, true],
    ['C3', 'Kevin Wong', '2210611', '02', false, false],
    ['C4', 'Zainab Ali', '2210690', '02', false, false],
    ['D1', 'Ryan Goh', '2210722', '02', false, false],
    ['D2', 'Priya Devi', '2210754', '02', false, false],
    ['D3', 'Amirul Hakim', '2210801', '02', false, false],
    ['E1', 'Chloe Teo', '2210843', '03', false, false],
    ['E2', 'Irfan Zaki', '2210889', '03', true, false],
    ['E4', 'Lina Chong', '2210940', '03', false, false],
    ['F2', 'Adam Yusuf', '2210962', '03', false, false],
    ['F4', 'Hannah Lee', '2210998', '03', false, false],
  ];

  const occupants: SeatOccupant[] = seeds.map(
    ([seatCode, studentName, matricId, section, isCheckedOut, isVerified]) => ({
      seatCode,
      matricId,
      studentName,
      firstName: studentName.split(/\s+/)[0] || matricId,
      section,
      isCheckedOut,
      isVerified,
    }),
  );

  return {
    venue: {
      building: 'N28A',
      hall: 'Exam Hall A',
      type: 'classroom',
      row: 6,
      column: 4,
      aisle: 2,
      aisles: [2],
    },
    occupants,
    selectedSeats: [],
    searchQuery: '',
  };
}

/**
 * Seeded Lecture Hall demo snapshot (8x8, 2 walking aisles + mid-hall walkway)
 * showcasing tiered cinema-style auditorium seating.
 */
export function buildSeededLectureHallSnapshot(): SeatMapSnapshot {
  const occupiedCodes: Array<[string, boolean, boolean]> = [
    ['A1', false, true],
    ['A2', false, false],
    ['A3', false, true],
    ['A4', false, false],
    ['A5', false, false],
    ['A6', false, true],
    ['A7', false, false],
    ['B1', false, false],
    ['B3', false, true],
    ['B4', false, false],
    ['B5', true, true],
    ['B6', false, false],
    ['B8', false, false],
    ['C2', false, false],
    ['C3', false, false],
    ['C4', false, true],
    ['C5', false, false],
    ['C7', false, false],
    ['D1', false, false],
    ['D3', true, false],
    ['D4', false, false],
    ['D6', false, false],
    ['D8', false, true],
    ['E2', false, false],
    ['E4', false, false],
    ['E5', false, false],
    ['E6', false, false],
    ['F1', false, false],
    ['F3', false, false],
    ['F5', false, false],
    ['F7', true, false],
    ['G2', false, false],
    ['G4', false, false],
    ['G6', false, false],
    ['H3', false, false],
    ['H6', false, false],
  ];

  const occupants: SeatOccupant[] = occupiedCodes.map(([seatCode, isCheckedOut, isVerified], i) => {
    const matricId = `221${String(1000 + i).slice(-4)}`;
    return {
      seatCode,
      matricId,
      studentName: `Student ${i + 1}`,
      firstName: `Student`,
      section: `0${(i % 3) + 1}`,
      isCheckedOut,
      isVerified,
    };
  });

  return {
    venue: {
      building: 'N28A',
      hall: 'DK 1',
      type: 'lecture_hall',
      row: 8,
      column: 8,
      aisle: 2,
      aisles: [2, 6],
    },
    occupants,
    selectedSeats: [],
    searchQuery: '',
  };
}

export function buildSeededDemoSnapshot(type: VenueType = 'classroom'): SeatMapSnapshot {
  return type === 'lecture_hall'
    ? buildSeededLectureHallSnapshot()
    : buildSeededClassroomSnapshot();
}

function parseVenueFromMap(data: Record<string, unknown>, fallbackHall = 'Exam Hall A'): VenueConfig {
  const row = typeof data.row === 'number' ? Math.max(1, Math.floor(data.row)) : 6;
  const column = typeof data.column === 'number' ? Math.max(1, Math.floor(data.column)) : 4;
  const hall = typeof data.hall === 'string' && data.hall.trim() ? data.hall.trim() : fallbackHall;
  const type = normalizeVenueType(data.type ?? data.venueType, { hall, row, column });
  const parsedAisles = parseAisles(data.aisles ?? data.aisle, column);
  const primaryAisle = parsedAisles.length > 0 ? parsedAisles[0] : Math.floor(column / 2);

  return {
    building: typeof data.building === 'string' ? data.building.trim() : '',
    hall,
    type,
    row,
    column,
    aisle: primaryAisle,
    aisles: parsedAisles,
  };
}

/**
 * Subscribes directly to Cloud Firestore (`exams/{examId}`, `venues/{building}_{hall}`,
 * and `exams/{examId}/attendances`) when running standalone on the web.
 */
export async function subscribeFirestoreExamSeatMap(
  examId: string,
  onUpdate: (venue: VenueConfig, occupants: SeatOccupant[]) => void,
): Promise<Unsubscribe> {
  if (!examId || examId.startsWith('mock-')) {
    const demo = buildSeededClassroomSnapshot();
    onUpdate(demo.venue, demo.occupants);
    return () => {};
  }

  const app = ensureFirebaseApp();
  const db = getFirestore(app);
  let venueConfig: VenueConfig = {
    building: '',
    hall: 'Exam Hall',
    type: 'classroom',
    row: 6,
    column: 4,
    aisle: 2,
    aisles: [2],
  };

  try {
    const examSnap = await getDoc(doc(db, 'exams', examId));
    if (examSnap.exists()) {
      const examData = examSnap.data();
      const building = typeof examData.building === 'string' ? examData.building.trim() : '';
      const hall =
        typeof examData.hall === 'string'
          ? examData.hall.trim()
          : typeof examData.venue === 'string'
            ? examData.venue.trim()
            : '';

      if (building && hall) {
        const venueDoc = await getDoc(doc(db, 'venues', `${building}_${hall}`));
        if (venueDoc.exists()) {
          venueConfig = parseVenueFromMap(venueDoc.data(), hall);
        }
      } else if (hall) {
        const q = query(collection(db, 'venues'), where('hall', '==', hall), limit(1));
        const qSnap = await getDocs(q);
        if (!qSnap.empty) {
          venueConfig = parseVenueFromMap(qSnap.docs[0].data(), hall);
        }
      }
    }
  } catch {
    // Firestore security rules require auth; Flutter WebView bridge pushes live authenticated snapshots.
  }

  return onSnapshot(
    collection(db, 'exams', examId, 'attendances'),
    (snap) => {
      const occupants: SeatOccupant[] = snap.docs.map((d) => {
        const data = d.data();
        const matricId = String(data.matric_id ?? data.matricId ?? d.id).trim().toUpperCase();
        const studentName = String(data.studentName ?? data.name ?? matricId).trim();
        return {
          seatCode: String(data.seatCode ?? '').trim().toUpperCase(),
          matricId,
          studentName,
          firstName: studentName.split(/\s+/)[0] || matricId,
          section: String(data.section ?? '').trim(),
          isCheckedOut: data.status === 'checkedOut',
          isVerified: Boolean(data.isVerified),
        };
      });
      onUpdate(venueConfig, occupants);
    },
    () => {
      // Ignore permission errors prior to Flutter bridge push.
    },
  );
}
