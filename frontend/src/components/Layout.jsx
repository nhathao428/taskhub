import { useLocation, Link } from 'react-router-dom'
import { MdInfoOutline } from 'react-icons/md'
import Sidebar from './Sidebar'
import LanguageSwitcher from './LanguageSwitcher'
import { useTranslation } from '../context/LanguageContext'
import { useAuth } from '../context/AuthContext'

const ROUTE_TITLES = {
  '/dashboard': 'Bảng điều khiển',
  '/employees': 'Nhân viên',
  '/projects': 'Dự án',
  '/tasks': 'Công việc',
  '/attendance': 'Chấm công',
  '/office-locations': 'Văn phòng',
  '/ai-suggestions': 'AI Gợi ý',
  '/users': 'Người dùng',
  '/my-tasks': 'Công việc của tôi',
  '/my-attendance': 'Chấm công của tôi',
}

function DemoBanner() {
  const { t } = useTranslation()
  return (
    <div className="flex flex-wrap items-center justify-center gap-x-3 gap-y-1.5 bg-amber-500 text-white px-4 py-2 text-sm leading-5 flex-shrink-0">
      <span className="flex items-center gap-2 font-medium">
        <MdInfoOutline className="text-lg flex-shrink-0" />
        {t('Chế độ dùng thử — bạn đang xem dữ liệu mẫu.')}
      </span>
      <Link
        to="/login"
        className="bg-white text-amber-700 font-semibold px-3 py-0.5 rounded-md hover:bg-amber-50 transition-colors"
      >
        {t('Đăng nhập để dùng đầy đủ')}
      </Link>
    </div>
  )
}

export default function Layout({ children }) {
  const { pathname } = useLocation()
  const { t, lang } = useTranslation()
  const { isDemo } = useAuth()
  const titleKey = ROUTE_TITLES[pathname]
  const title = titleKey ? t(titleKey) : 'TaskHub'
  const today = new Date().toLocaleDateString(lang === 'en' ? 'en-US' : 'vi-VN', {
    weekday: 'long',
    year: 'numeric',
    month: 'long',
    day: 'numeric',
  })

  return (
    <div className="flex flex-col h-screen supports-[height:100dvh]:h-dvh bg-slate-50">
      {isDemo && <DemoBanner />}
      <div className="flex flex-1 min-h-0 overflow-hidden">
        <Sidebar />
        <div className="flex-1 min-w-0 flex flex-col overflow-hidden">
          <header className="bg-white border-b border-slate-200/80 h-[72px] short:h-14 px-4 md:px-6 flex items-center justify-between gap-3 flex-shrink-0">
            <div className="min-w-0">
              <h2 className="text-lg font-semibold leading-6 text-slate-900 tracking-tight truncate">{title}</h2>
              <p className="text-xs leading-4 text-slate-500 capitalize mt-0.5 truncate">{today}</p>
            </div>
            <LanguageSwitcher className="flex-shrink-0" />
          </header>
          <main className="flex-1 overflow-y-auto p-4 md:p-6">{children}</main>
        </div>
      </div>
    </div>
  )
}
