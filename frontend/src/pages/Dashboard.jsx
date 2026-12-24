import { useEffect, useState } from 'react'
import { Pie, Bar } from 'react-chartjs-2'
import {
  Chart as ChartJS,
  ArcElement,
  Tooltip,
  Legend,
  CategoryScale,
  LinearScale,
  BarElement,
  Title,
} from 'chart.js'
import {
  MdPeople,
  MdFolder,
  MdCheckCircle,
  MdAccessTime,
  MdTrendingUp,
  MdOutlinePieChart,
  MdOutlineBarChart,
  MdAssignmentTurnedIn,
  MdPlayArrow,
  MdHourglassEmpty,
  MdEventAvailable,
} from 'react-icons/md'
import api from '../api/axios'
import { useAuth } from '../context/AuthContext'
import { useTranslation } from '../context/LanguageContext'

ChartJS.register(ArcElement, Tooltip, Legend, CategoryScale, LinearScale, BarElement, Title)

// Hai biểu đồ cạnh nhau cao bằng nhau (h-72), không tự co theo tỉ lệ riêng.
const pieOptions = { maintainAspectRatio: false }

function StatCard({ icon: Icon, label, value, color = 'brand' }) {
  const palette = {
    brand:   { bg: 'bg-brand-600',   tint: 'bg-brand-100',   ring: 'ring-brand-100' },
    sky:     { bg: 'bg-sky-600',     tint: 'bg-sky-100',     ring: 'ring-sky-100' },
    emerald: { bg: 'bg-emerald-600', tint: 'bg-emerald-100', ring: 'ring-emerald-100' },
    amber:   { bg: 'bg-amber-500',   tint: 'bg-amber-100',   ring: 'ring-amber-100' },
    rose:    { bg: 'bg-rose-500',    tint: 'bg-rose-100',    ring: 'ring-rose-100' },
    indigo:  { bg: 'bg-indigo-600',  tint: 'bg-indigo-100',  ring: 'ring-indigo-100' },
  }[color] || { bg: 'bg-brand-600', tint: 'bg-brand-100', ring: 'ring-brand-100' }
  return (
    <div className="relative overflow-hidden bg-white rounded-2xl shadow-soft ring-1 ring-slate-200/70 p-4 md:p-5 hover:shadow-soft-md transition-shadow">
      <div className="flex h-full flex-col justify-between gap-3">
        <p className="text-[11px] font-semibold leading-4 text-slate-500 uppercase tracking-[0.08em]">
          {label}
        </p>
        <div className="flex items-center justify-between gap-3">
          <p className="text-3xl font-bold text-slate-900 leading-10">{value}</p>
          <div className={`flex h-10 w-10 flex-shrink-0 items-center justify-center rounded-xl ${palette.bg} ring-4 ${palette.ring}`}>
            <Icon className="text-white text-xl" />
          </div>
        </div>
      </div>
    </div>
  )
}

function ChartCard({ title, icon: Icon, children, empty }) {
  return (
    <div className="min-w-0 bg-white rounded-2xl shadow-soft ring-1 ring-slate-200/70 p-4 md:p-6">
      <div className="flex items-center gap-2 mb-4">
        <Icon className="text-brand-600 text-xl flex-shrink-0" />
        <h2 className="text-base font-semibold leading-6 text-slate-800">{title}</h2>
      </div>
      {empty ? (
        <p className="text-slate-400 text-center py-10 text-sm">{empty}</p>
      ) : (
        children
      )}
    </div>
  )
}

export default function Dashboard() {
  const { user } = useAuth()
  const role = user?.role || 'EMPLOYEE'
  if (role === 'EMPLOYEE') {
    return <EmployeeDashboard />
  }
  return <ManagerDashboard />
}

function ManagerDashboard() {
  const { t } = useTranslation()
  const [stats, setStats] = useState({ employees: 0, projects: 0, tasks: 0, todayAttendance: 0 })
  const [tasks, setTasks] = useState([])
  const [employees, setEmployees] = useState([])
  const [loading, setLoading] = useState(true)

  useEffect(() => {
    const fetchData = async () => {
      try {
        const [empRes, projRes, taskRes, attRes] = await Promise.all([
          api.get('/api/employees'),
          api.get('/api/projects'),
          api.get('/api/tasks'),
          api.get('/api/attendance'),
        ])

        const today = new Date().toISOString().split('T')[0]
        const todayCount = (attRes.data?.data ?? attRes.data ?? []).filter((a) => {
          const d = a.date ? a.date.split('T')[0] : ''
          return d === today
        }).length

        setStats({
          employees: (empRes.data?.data ?? empRes.data ?? []).length,
          projects: (projRes.data?.data ?? projRes.data ?? []).length,
          tasks: (taskRes.data?.data ?? taskRes.data ?? []).length,
          todayAttendance: todayCount,
        })
        setTasks(taskRes.data?.data ?? taskRes.data ?? [])
        setEmployees(empRes.data?.data ?? empRes.data ?? [])
      } catch {
        // Dashboard degrade về 0 nếu tải lỗi — không log ra console ở production.
      } finally {
        setLoading(false)
      }
    }
    fetchData()
  }, [])

  const completedCount = tasks.filter((t) =>
    ['COMPLETED', 'Completed', 'completed'].includes(t.status)
  ).length
  const completionRate = tasks.length > 0 ? Math.round((completedCount / tasks.length) * 100) : 0

  const taskStatusData = {
    labels: [t('Chờ xử lý'), t('Đang thực hiện'), t('Hoàn thành')],
    datasets: [
      {
        data: [
          tasks.filter((t) => ['PENDING', 'Pending', 'pending'].includes(t.status)).length,
          tasks.filter((t) => ['IN_PROGRESS', 'In Progress', 'in_progress'].includes(t.status)).length,
          completedCount,
        ],
        backgroundColor: ['#f59e0b', '#3b82f6', '#10b981'],
        borderWidth: 0,
        hoverOffset: 8,
      },
    ],
  }

  const deptMap = employees.reduce((acc, emp) => {
    const dept = emp.department || t('Khác')
    acc[dept] = (acc[dept] || 0) + 1
    return acc
  }, {})

  const deptData = {
    labels: Object.keys(deptMap),
    datasets: [
      {
        label: t('Số nhân viên'),
        data: Object.values(deptMap),
        backgroundColor: '#6366f1',
        borderRadius: 8,
        maxBarThickness: 40,
      },
    ],
  }

  const barOptions = {
    responsive: true,
    maintainAspectRatio: false,
    plugins: { legend: { display: false }, title: { display: false } },
    scales: { y: { beginAtZero: true, ticks: { stepSize: 1 } } },
  }

  if (loading) {
    return (
      <div className="flex items-center justify-center h-64">
        <div className="animate-spin rounded-full h-12 w-12 border-4 border-indigo-100 border-t-indigo-600" />
      </div>
    )
  }

  return (
    <div className="space-y-4 md:space-y-6">
      <div className="relative overflow-hidden rounded-2xl p-4 md:p-6 text-white shadow-brand-glow bg-slate-900">
        <div className="absolute inset-0 bg-[radial-gradient(ellipse_at_top_left,_rgba(99,102,241,0.85),transparent_55%),radial-gradient(ellipse_at_top_right,_rgba(217,70,239,0.55),transparent_55%),radial-gradient(ellipse_at_bottom_right,_rgba(56,189,248,0.45),transparent_55%)]" />
        <div className="absolute -top-24 -right-24 w-72 h-72 bg-fuchsia-500/30 rounded-full blur-3xl" />
        <div className="absolute -bottom-20 -left-20 w-72 h-72 bg-brand-500/30 rounded-full blur-3xl" />
        <div className="absolute inset-0 opacity-[0.04] bg-[linear-gradient(rgba(255,255,255,0.6)_1px,transparent_1px),linear-gradient(90deg,rgba(255,255,255,0.6)_1px,transparent_1px)] bg-[size:32px_32px]" />
        <div className="relative flex items-center justify-between flex-wrap gap-4">
          <div>
            <h2 className="text-xl font-bold tracking-tight">{t('Tổng quan hệ thống')}</h2>
            <p className="text-sm text-brand-100 mt-1.5">
              {t('{tasks} công việc đã được tạo, {done} đã hoàn thành', {
                tasks: tasks.length,
                done: completedCount,
              })}
            </p>
          </div>
          <div className="flex items-center gap-3 bg-white/15 backdrop-blur rounded-xl px-4 py-2.5 ring-1 ring-white/20">
            <MdTrendingUp className="text-2xl" />
            <div>
              <p className="text-[11px] text-brand-100 uppercase tracking-wider font-semibold">{t('Tỷ lệ hoàn thành')}</p>
              <p className="text-2xl font-bold leading-tight">{completionRate}%</p>
            </div>
          </div>
        </div>
      </div>

      <div className="grid grid-cols-2 md:grid-cols-4 gap-4">
        <StatCard icon={MdPeople}      label={t('Nhân viên')}         value={stats.employees}       color="brand" />
        <StatCard icon={MdFolder}      label={t('Dự án')}             value={stats.projects}        color="sky" />
        <StatCard icon={MdCheckCircle} label={t('Công việc')}         value={stats.tasks}           color="emerald" />
        <StatCard icon={MdAccessTime}  label={t('Chấm công hôm nay')} value={stats.todayAttendance} color="amber" />
      </div>

      <div className="grid grid-cols-1 md:grid-cols-2 gap-4 md:gap-6">
        <ChartCard
          title={t('Phân bổ trạng thái công việc')}
          icon={MdOutlinePieChart}
          empty={tasks.length === 0 ? t('Chưa có công việc') : null}
        >
          <div className="h-72">
            <Pie data={taskStatusData} options={pieOptions} />
          </div>
        </ChartCard>

        <ChartCard
          title={t('Nhân viên theo phòng ban')}
          icon={MdOutlineBarChart}
          empty={Object.keys(deptMap).length === 0 ? t('Chưa có dữ liệu nhân viên') : null}
        >
          <div className="h-72">
            <Bar data={deptData} options={barOptions} />
          </div>
        </ChartCard>
      </div>
    </div>
  )
}

function EmployeeDashboard() {
  const { user } = useAuth()
  const { t } = useTranslation()
  const [tasks, setTasks] = useState([])
  const [attendance, setAttendance] = useState([])
  const [loading, setLoading] = useState(true)

  useEffect(() => {
    const fetchData = async () => {
      try {
        const [tRes, aRes] = await Promise.all([
          api.get('/api/tasks/me').catch(() => ({ data: { data: [] } })),
          api.get('/api/attendance/me').catch(() => ({ data: { data: [] } })),
        ])
        setTasks(tRes.data?.data ?? tRes.data ?? [])
        setAttendance(aRes.data?.data ?? aRes.data ?? [])
      } finally {
        setLoading(false)
      }
    }
    fetchData()
  }, [])

  if (loading) {
    return (
      <div className="flex items-center justify-center h-64">
        <div className="animate-spin rounded-full h-12 w-12 border-4 border-indigo-100 border-t-indigo-600" />
      </div>
    )
  }

  const pendingCount = tasks.filter((t) => (t.status || '').toLowerCase() === 'pending').length
  const inProgressCount = tasks.filter((t) => (t.status || '').toLowerCase() === 'in_progress').length
  const completedCount = tasks.filter((t) => (t.status || '').toLowerCase() === 'completed').length
  const completionRate = tasks.length > 0 ? Math.round((completedCount / tasks.length) * 100) : 0

  const today = new Date().toISOString().split('T')[0]
  const monthPrefix = today.substring(0, 7)
  const attendanceThisMonth = attendance.filter((a) => (a.date || '').startsWith(monthPrefix)).length

  const myTaskStatusData = {
    labels: [t('Chờ xử lý'), t('Đang thực hiện'), t('Hoàn thành')],
    datasets: [
      {
        data: [pendingCount, inProgressCount, completedCount],
        backgroundColor: ['#f59e0b', '#3b82f6', '#10b981'],
        borderWidth: 0,
        hoverOffset: 8,
      },
    ],
  }

  const upcoming = [...tasks]
    .filter((t) => t.dueDate && (t.status || '').toLowerCase() !== 'completed')
    .sort((a, b) => String(a.dueDate).localeCompare(String(b.dueDate)))
    .slice(0, 5)

  return (
    <div className="space-y-4 md:space-y-6">
      <div className="relative overflow-hidden rounded-2xl p-4 md:p-6 text-white shadow-soft-lg bg-slate-900">
        <div className="absolute inset-0 bg-[radial-gradient(ellipse_at_top_left,_rgba(16,185,129,0.85),transparent_55%),radial-gradient(ellipse_at_top_right,_rgba(20,184,166,0.55),transparent_55%),radial-gradient(ellipse_at_bottom_right,_rgba(56,189,248,0.45),transparent_55%)]" />
        <div className="absolute -top-24 -right-24 w-72 h-72 bg-teal-500/30 rounded-full blur-3xl" />
        <div className="absolute -bottom-20 -left-20 w-72 h-72 bg-emerald-500/30 rounded-full blur-3xl" />
        <div className="absolute inset-0 opacity-[0.04] bg-[linear-gradient(rgba(255,255,255,0.6)_1px,transparent_1px),linear-gradient(90deg,rgba(255,255,255,0.6)_1px,transparent_1px)] bg-[size:32px_32px]" />
        <div className="relative flex items-center justify-between flex-wrap gap-4">
          <div>
            <h2 className="text-xl font-bold tracking-tight">{t('Xin chào, {name}!', { name: user?.username })}</h2>
            <p className="text-sm text-emerald-50 mt-1.5">
              {t('Bạn có {tasks} công việc được giao, {done} đã hoàn thành.', {
                tasks: tasks.length,
                done: completedCount,
              })}
            </p>
          </div>
          <div className="flex items-center gap-3 bg-white/15 backdrop-blur rounded-xl px-4 py-2.5 ring-1 ring-white/20">
            <MdTrendingUp className="text-2xl" />
            <div>
              <p className="text-[11px] text-emerald-50 uppercase tracking-wider font-semibold">{t('Tỷ lệ hoàn thành')}</p>
              <p className="text-2xl font-bold leading-tight">{completionRate}%</p>
            </div>
          </div>
        </div>
      </div>

      <div className="grid grid-cols-2 md:grid-cols-4 gap-4">
        <StatCard icon={MdHourglassEmpty}     label={t('Chờ xử lý')}            value={pendingCount}        color="amber" />
        <StatCard icon={MdPlayArrow}          label={t('Đang thực hiện')}       value={inProgressCount}     color="brand" />
        <StatCard icon={MdAssignmentTurnedIn} label={t('Đã hoàn thành')}        value={completedCount}      color="emerald" />
        <StatCard icon={MdEventAvailable}     label={t('Chấm công tháng này')}  value={attendanceThisMonth} color="rose" />
      </div>

      <div className="grid grid-cols-1 md:grid-cols-2 gap-4 md:gap-6">
        <ChartCard title={t('Công việc của tôi theo trạng thái')} icon={MdOutlinePieChart} empty={tasks.length === 0 ? t('Bạn chưa có công việc nào') : null}>
          <div className="h-72">
            <Pie data={myTaskStatusData} options={pieOptions} />
          </div>
        </ChartCard>

        <ChartCard title={t('Công việc sắp đến hạn')} icon={MdAccessTime} empty={upcoming.length === 0 ? t('Không có công việc nào sắp đến hạn') : null}>
          <ul className="divide-y divide-gray-100">
            {upcoming.map((t) => (
              <li key={t.taskId ?? t.id} className="py-2 flex items-center justify-between">
                <div className="min-w-0">
                  <p className="text-sm font-medium text-gray-800 truncate">{t.title}</p>
                  <p className="text-xs text-gray-500 truncate">{t.requiredSkills || t.description || '—'}</p>
                </div>
                <span className="badge ml-3 flex-shrink-0 bg-indigo-100 text-indigo-700">
                  {String(t.dueDate).split('T')[0]}
                </span>
              </li>
            ))}
          </ul>
        </ChartCard>
      </div>
    </div>
  )
}
