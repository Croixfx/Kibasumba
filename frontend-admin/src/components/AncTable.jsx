import { useState } from 'react';
import toast from 'react-hot-toast';

import { api, errorMessage } from '../lib/api.js';
import Collapsible from './Collapsible.jsx';

const FIELDS = [
  { key: 'visit_date', label: 'Itariki asuzumiweho', type: 'date' },
  { key: 'mother_weight_kg', label: 'Ibiro (kg)', type: 'number' },
  { key: 'mother_height_cm', label: 'Uburebure (cm)', type: 'number' },
  { key: 'fetal_position', label: 'Uko umwana ameze mu nda', type: 'text' },
  { key: 'fetal_heartbeat', label: "Gutera k'umutima", type: 'text' },
  { key: 'next_visit_date', label: 'Itariki azagarukira', type: 'date' },
  { key: 'notes', label: 'Icyitonderwa', type: 'text', wide: true },
];

function emptyRow(visitNumber) {
  return {
    visit_number: visitNumber,
    visit_date: '',
    mother_weight_kg: '',
    mother_height_cm: '',
    fetal_position: '',
    fetal_heartbeat: '',
    next_visit_date: '',
    notes: '',
  };
}

function buildRows(visits) {
  const byNumber = Object.fromEntries(visits.map((v) => [v.visit_number, v]));
  return Array.from({ length: 8 }, (_, i) => {
    const saved = byNumber[i + 1];
    return saved
      ? {
          ...emptyRow(i + 1),
          ...Object.fromEntries(
            Object.entries(saved).map(([k, v]) => [k, v ?? '']),
          ),
        }
      : emptyRow(i + 1);
  });
}

/**
 * Section B — "Kwipimisha Inda": one card per visit (8 total). Cards use a
 * responsive field grid so the page never scrolls horizontally.
 */
export default function AncTable({ woman, hasPregnancy, visits, onVisitSaved }) {
  const [rows, setRows] = useState(() => buildRows(visits));
  const [savingRow, setSavingRow] = useState(null);
  const [showHistory, setShowHistory] = useState(false);
  // Which row is on screen right now. null = "follow the default" (the
  // next unfilled visit, or nothing once all 8 are done). Set explicitly
  // when the midwife opens a past visit from history, to correct it.
  const [openIndex, setOpenIndex] = useState(null);

  // First not-yet-filled visit, in order; -1 once all 8 are done.
  const nextIndex = rows.findIndex((r) => !r.visit_date);
  const allDone = nextIndex === -1;
  const displayIndex = openIndex ?? (allDone ? null : nextIndex);
  const displayRow = displayIndex != null ? rows[displayIndex] : null;
  const hasHistory = rows.some((r) => r.visit_date);

  function setCell(index, key, value) {
    setRows((rs) => rs.map((r, i) => (i === index ? { ...r, [key]: value } : r)));
  }

  async function saveRow(index) {
    const row = rows[index];
    setSavingRow(index);
    try {
      const payload = { phone_number: woman.phone_number };
      for (const [key, value] of Object.entries(row)) {
        payload[key] = value === '' ? null : value;
      }
      // Text fields must be "" not null for DRF blank CharFields.
      for (const key of ['fetal_position', 'fetal_heartbeat', 'notes']) {
        payload[key] = row[key] ?? '';
      }
      const { data } = await api.post(
        '/api/pregnancy/midwife/anc-visit/',
        payload,
      );
      setRows((rs) =>
        rs.map((r, i) =>
          i === index
            ? {
                ...r,
                ...Object.fromEntries(
                  Object.entries(data).map(([k, v]) => [k, v ?? '']),
                ),
              }
            : r,
        ),
      );
      toast.success(`Inshuro ya ${row.visit_number} yabitswe`);
      onVisitSaved?.(data);
      // Back to the default view: the row just saved collapses and the
      // next unfilled visit (if any) takes its place automatically.
      setOpenIndex(null);
      setShowHistory(false);
    } catch (err) {
      toast.error(errorMessage(err));
    } finally {
      setSavingRow(null);
    }
  }

  return (
    <Collapsible title="Kwipimisha Inda">
      {!hasPregnancy && (
        <p className="rounded-lg bg-amber-50 px-4 py-3 text-sm text-amber-800">
          Banza ubike Umwirondoro (Section A) mbere yo kwandika ibipimo.
        </p>
      )}
      {hasPregnancy && (
        <>
          <div className="mb-4 flex items-center justify-between">
            <span className="text-sm text-gray-500">
              Inshuro {Math.min((nextIndex === -1 ? 8 : nextIndex) + 1, 8)}/8
              {allDone && ' — zuzuye'}
            </span>
            {hasHistory && (
              <button
                type="button"
                onClick={() => {
                  setShowHistory((h) => !h);
                  setOpenIndex(null);
                }}
                className="text-sm font-medium text-teal-700 hover:underline"
              >
                {showHistory ? 'Funga amateka' : 'Reba inshuro zabanjirije'}
              </button>
            )}
          </div>

          {showHistory && (
            <div className="mb-4 space-y-2">
              {rows.map(
                (row, index) =>
                  row.visit_date && (
                    <button
                      key={row.visit_number}
                      type="button"
                      onClick={() => {
                        setOpenIndex(index);
                        setShowHistory(false);
                      }}
                      className="flex w-full items-center justify-between rounded-lg border border-gray-200 bg-gray-50 px-4 py-2.5 text-sm hover:bg-gray-100"
                    >
                      <span className="font-medium text-gray-700">
                        Inshuro ya {row.visit_number}
                      </span>
                      <span className="text-gray-500">{row.visit_date}</span>
                    </button>
                  ),
              )}
            </div>
          )}

          {displayRow && (
            <div className="rounded-xl border-l-4 border-teal-500 bg-gray-50 p-4">
              <div className="mb-3 flex items-center justify-between gap-2">
                <span className="flex items-center gap-2 font-semibold text-gray-800">
                  Inshuro ya {displayRow.visit_number}
                  {displayIndex === nextIndex ? (
                    <span className="rounded-full bg-teal-100 px-2 py-0.5 text-xs font-medium text-teal-700">
                      Inshuro ikurikira
                    </span>
                  ) : (
                    <span className="rounded-full bg-amber-100 px-2 py-0.5 text-xs font-medium text-amber-700">
                      Guhindura
                    </span>
                  )}
                </span>
                <button
                  type="button"
                  onClick={() => saveRow(displayIndex)}
                  disabled={savingRow === displayIndex}
                  className="rounded-md bg-teal-600 px-4 py-1.5 text-sm font-semibold text-white hover:bg-teal-700 disabled:opacity-50"
                >
                  {savingRow === displayIndex ? '...' : 'Bika'}
                </button>
              </div>
              <div className="grid grid-cols-1 gap-3 sm:grid-cols-2 md:grid-cols-3">
                {FIELDS.map((f) => (
                  <div
                    key={f.key}
                    className={f.wide ? 'sm:col-span-2 md:col-span-3' : ''}
                  >
                    <label className="mb-1 block text-xs font-medium text-gray-500">
                      {f.label}
                    </label>
                    <input
                      type={f.type}
                      step={f.type === 'number' ? '0.1' : undefined}
                      value={displayRow[f.key]}
                      onChange={(e) =>
                        setCell(displayIndex, f.key, e.target.value)
                      }
                      className="w-full rounded-md border border-gray-300 bg-white px-2 py-1.5 text-sm focus:border-teal-500 focus:outline-none"
                    />
                  </div>
                ))}
              </div>
            </div>
          )}

          {allDone && !displayRow && (
            <p className="rounded-lg bg-teal-50 px-4 py-3 text-sm text-teal-800">
              Inshuro zose (8) zuzuye.
            </p>
          )}
        </>
      )}
    </Collapsible>
  );
}
