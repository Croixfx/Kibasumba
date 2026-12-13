import { useState } from 'react';

/** Eye / eye-slash toggle, drawn by hand (no icon library dependency). */
function EyeIcon({ open }) {
  if (open) {
    return (
      <svg
        viewBox="0 0 24 24"
        fill="none"
        stroke="currentColor"
        strokeWidth="1.8"
        strokeLinecap="round"
        strokeLinejoin="round"
        width="20"
        height="20"
      >
        <path d="M2 12C4.5 7 8 4.5 12 4.5S19.5 7 22 12c-2.5 5-6 7.5-10 7.5S4.5 17 2 12Z" />
        <circle cx="12" cy="12" r="2.75" />
      </svg>
    );
  }
  return (
    <svg
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.8"
      strokeLinecap="round"
      strokeLinejoin="round"
      width="20"
      height="20"
    >
      <path d="M6.2 6.2C4.3 7.5 2.9 9.5 2 12c1.3 2.6 3.1 4.6 5.2 5.9C8.9 19 10.4 19.5 12 19.5c1.1 0 2.2-.2 3.2-.6" />
      <path d="M2 12C4.5 7 8 4.5 12 4.5c1.4 0 2.7.25 3.9.72M22 12c-1 2-2.4 3.7-4.1 4.9M9.6 9.6a2.75 2.75 0 0 0 3.9 3.9" />
      <path d="M3 3l18 18" />
    </svg>
  );
}

export default function Collapsible({ title, defaultOpen = false, children }) {
  const [open, setOpen] = useState(defaultOpen);
  return (
    <section className="rounded-2xl bg-white shadow">
      <div className="flex w-full items-center gap-2 px-6 py-4">
        <span className="text-lg font-bold text-gray-800">{title}</span>
        <button
          type="button"
          onClick={() => setOpen(!open)}
          aria-label={open ? 'Funga' : 'Fungura'}
          aria-pressed={open}
          className="rounded-full p-1.5 text-gray-400 hover:bg-gray-100 hover:text-gray-600"
        >
          <EyeIcon open={open} />
        </button>
      </div>
      {open && <div className="border-t border-gray-100 p-6">{children}</div>}
    </section>
  );
}
