import { useEffect } from 'react'
import { MdClose } from 'react-icons/md'

export default function Modal({ isOpen, onClose, title, children }) {
  useEffect(() => {
    if (isOpen) {
      document.body.style.overflow = 'hidden'
    } else {
      document.body.style.overflow = 'unset'
    }
    return () => {
      document.body.style.overflow = 'unset'
    }
  }, [isOpen])

  if (!isOpen) return null

  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center">
      <div
        className="absolute inset-0 bg-black bg-opacity-50"
        onClick={onClose}
      />
      <div className="relative bg-white rounded-2xl shadow-soft-lg ring-1 ring-slate-200/70 w-full max-w-lg mx-4 max-h-[90vh] overflow-y-auto">
        <div className="flex items-center justify-between gap-4 px-6 py-4 short:py-3 border-b border-slate-200/70">
          <h2 className="text-lg font-semibold leading-7 text-slate-900 tracking-tight">{title}</h2>
          <button
            onClick={onClose}
            className="-mr-1 flex h-8 w-8 flex-shrink-0 items-center justify-center text-slate-400 hover:text-slate-600 transition-colors"
          >
            <MdClose className="text-2xl" />
          </button>
        </div>
        <div className="p-6 short:py-4">{children}</div>
      </div>
    </div>
  )
}
