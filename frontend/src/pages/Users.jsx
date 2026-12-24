import { useState } from 'react'
import { useUsers } from '../hooks/useUsers'
import { useTranslation } from '../context/LanguageContext'
import { EmptyState } from '../components/Illustrations'

const roleLabel = { ADMIN: 'Quản trị viên', MANAGER: 'Quản lý', EMPLOYEE: 'Nhân viên' }
const roleBadge = {
  ADMIN: 'bg-fuchsia-100 text-fuchsia-700',
  MANAGER: 'bg-brand-100 text-brand-700',
  EMPLOYEE: 'bg-slate-100 text-slate-600',
}

export default function Users() {
  const { users, loading, error, updateRole } = useUsers()
  const { t } = useTranslation()
  const [savingId, setSavingId] = useState(null)
  const [message, setMessage] = useState('')

  const handleRoleChange = async (user, role) => {
    if (role === user.role) return
    setSavingId(user.userId)
    setMessage('')
    try {
      await updateRole(user.userId, role)
      setMessage(
        t('Đã đổi vai trò của "{name}" thành {role}.', {
          name: user.username,
          role: t(roleLabel[role]),
        })
      )
    } catch (err) {
      setMessage(err.response?.data?.message || t('Đổi vai trò thất bại.'))
    } finally {
      setSavingId(null)
    }
  }

  return (
    <div>
      <h1 className="page-title">{t('Người dùng & Phân quyền')}</h1>
      <p className="page-sub mb-6">
        {t('Tài khoản mới đăng ký mặc định là Nhân viên. Quản trị viên đổi vai trò để cấp quyền quản lý.')}
      </p>

      {error && (
        <div className="p-3 mb-4 bg-red-50 border border-red-200 text-red-600 rounded-lg text-sm">
          {error}
        </div>
      )}
      {message && (
        <div className="p-3 mb-4 bg-brand-50 border border-brand-200 text-brand-700 rounded-lg text-sm">
          {message}
        </div>
      )}

      <div className="table-card">
        {loading ? (
          <div className="flex justify-center py-12">
            <div className="animate-spin rounded-full h-10 w-10 border-b-2 border-brand-600" />
          </div>
        ) : (
          <table className="data-table">
            <thead>
              <tr>
                <th>{t('Tên đăng nhập')}</th>
                <th>Email</th>
                <th>{t('Vai trò hiện tại')}</th>
                <th>{t('Phân quyền')}</th>
              </tr>
            </thead>
            <tbody>
              {users.length === 0 ? (
                <tr>
                  <td colSpan={4} className="py-4"><EmptyState text={t('Chưa có người dùng nào.')} /></td>
                </tr>
              ) : (
                users.map((u, idx) => (
                  <tr
                    key={u.userId}
                    className={idx % 2 === 0 ? 'bg-white hover:bg-slate-50' : 'bg-slate-50/60 hover:bg-slate-100'}
                  >
                    <td className="font-medium text-slate-900">{u.username}</td>
                    <td className="text-slate-600">{u.email}</td>
                    <td>
                      <span className={`badge ${roleBadge[u.role] || roleBadge.EMPLOYEE}`}>
                        {roleLabel[u.role] ? t(roleLabel[u.role]) : u.role}
                      </span>
                    </td>
                    <td>
                      {u.role === 'ADMIN' ? (
                        <span className="text-slate-400 text-sm">{t('Không thể đổi')}</span>
                      ) : (
                        <select
                          value={u.role}
                          disabled={savingId === u.userId}
                          onChange={(e) => handleRoleChange(u, e.target.value)}
                          className="h-9 w-36 px-3 border border-slate-200 rounded-lg text-sm bg-white focus:outline-none focus:ring-2 focus:ring-brand-500 disabled:opacity-60"
                        >
                          <option value="EMPLOYEE">{t('Nhân viên')}</option>
                          <option value="MANAGER">{t('Quản lý')}</option>
                        </select>
                      )}
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        )}
      </div>
    </div>
  )
}
