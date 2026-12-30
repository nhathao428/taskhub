import { useState } from 'react'
import { MdAdd, MdEdit, MdDelete, MdSearch } from 'react-icons/md'
import Modal from '../components/Modal'
import GroupField from '../components/GroupField'
import { useEmployees } from '../hooks/useEmployees'
import { useTranslation } from '../context/LanguageContext'
import { EmptyState } from '../components/Illustrations'

const emptyForm = { firstName: '', lastName: '', position: '', department: '', group: '', skills: '' }

export default function Employees() {
  const { employees, loading, error: fetchError, createEmployee, updateEmployee, deleteEmployee } = useEmployees()
  const { t } = useTranslation()
  const [search, setSearch] = useState('')
  const [modalOpen, setModalOpen] = useState(false)
  const [editTarget, setEditTarget] = useState(null)
  const [form, setForm] = useState(emptyForm)
  const [saving, setSaving] = useState(false)
  const [error, setError] = useState('')

  const filtered = employees.filter((e) => {
    const q = search.toLowerCase()
    return (
      e.firstName?.toLowerCase().includes(q) ||
      e.lastName?.toLowerCase().includes(q) ||
      e.department?.toLowerCase().includes(q)
    )
  })

  const openAdd = () => {
    setEditTarget(null)
    setForm(emptyForm)
    setError('')
    setModalOpen(true)
  }

  const openEdit = (emp) => {
    setEditTarget(emp)
    setForm({
      firstName: emp.firstName || '',
      lastName: emp.lastName || '',
      position: emp.position || '',
      department: emp.department || '',
      group: emp.group || '',
      skills: emp.skills || '',
    })
    setError('')
    setModalOpen(true)
  }

  const handleDelete = async (id) => {
    if (!window.confirm(t('Bạn có chắc muốn xóa nhân viên này?'))) return
    try {
      await deleteEmployee(id)
    } catch (err) {
      const msg = err.response?.data?.message || t('Xóa thất bại.')
      alert(msg)
    }
  }

  const handleSave = async (e) => {
    e.preventDefault()
    setSaving(true)
    setError('')
    try {
      const payload = { ...form, group: form.group.trim() }
      if (editTarget) {
        await updateEmployee(editTarget.employeeId ?? editTarget.id, payload)
      } else {
        await createEmployee(payload)
      }
      setModalOpen(false)
    } catch (err) {
      setError(err.response?.data?.message || err.response?.data?.error || t('Lưu thất bại.'))
    } finally {
      setSaving(false)
    }
  }

  return (
    <div>
      <div className="page-head">
        <h1 className="page-title">{t('Nhân viên')}</h1>
        <button
          onClick={openAdd}
          className="btn-primary"
        >
          <MdAdd className="text-xl" /> {t('Thêm nhân viên')}
        </button>
      </div>

      {fetchError && (
        <div className="p-3 mb-4 bg-red-50 border border-red-200 text-red-600 rounded-lg text-sm">{fetchError}</div>
      )}

      <div className="bg-white rounded-2xl shadow-soft ring-1 ring-slate-200/70 p-4 mb-4">
        <div className="relative">
          <MdSearch className="absolute left-3 top-1/2 -translate-y-1/2 text-slate-400 text-xl" />
          <input
            type="text"
            placeholder={t('Tìm kiếm theo tên, phòng ban...')}
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            className="field pl-10"
          />
        </div>
      </div>

      <div className="table-card">
        {loading ? (
          <div className="flex justify-center py-12">
            <div className="animate-spin rounded-full h-10 w-10 border-b-2 border-brand-600" />
          </div>
        ) : (
          <table className="data-table">
            <thead>
              <tr>
                <th>{t('Họ')}</th>
                <th>{t('Tên')}</th>
                <th>{t('Chức vụ')}</th>
                <th>{t('Phòng ban')}</th>
                <th>{t('Nhóm')}</th>
                <th>{t('Hành động')}</th>
              </tr>
            </thead>
            <tbody>
              {filtered.length === 0 ? (
                <tr>
                  <td colSpan={6} className="py-4">
                    <EmptyState text={t('Không có nhân viên nào.')} />
                  </td>
                </tr>
              ) : (
                filtered.map((emp, idx) => (
                  <tr
                    key={emp.employeeId ?? emp.id}
                    className={idx % 2 === 0 ? 'bg-white hover:bg-slate-50' : 'bg-slate-50/60 hover:bg-slate-100'}
                  >
                    <td className="text-slate-900">{emp.firstName}</td>
                    <td className="text-slate-900">{emp.lastName}</td>
                    <td className="text-slate-600">{emp.position}</td>
                    <td className="text-slate-600">{emp.department}</td>
                    <td className="text-slate-600">{emp.group || '-'}</td>
                    <td>
                      <button
                        onClick={() => openEdit(emp)}
                        className="row-action text-brand-600 hover:text-brand-700 mr-4"
                      >
                        <MdEdit /> {t('Sửa')}
                      </button>
                      <button
                        onClick={() => handleDelete(emp.employeeId ?? emp.id)}
                        className="row-action text-rose-500 hover:text-rose-700"
                      >
                        <MdDelete /> {t('Xóa')}
                      </button>
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        )}
      </div>

      <Modal
        isOpen={modalOpen}
        onClose={() => setModalOpen(false)}
        title={editTarget ? t('Chỉnh sửa nhân viên') : t('Thêm nhân viên mới')}
      >
        <form onSubmit={handleSave} className="space-y-4">
          {error && (
            <div className="p-3 bg-red-50 border border-red-200 text-red-600 rounded-lg text-sm">{error}</div>
          )}
          <div className="grid grid-cols-2 gap-4">
            <div>
              <label className="field-label">{t('Họ')}</label>
              <input
                type="text"
                value={form.firstName}
                onChange={(e) => setForm({ ...form, firstName: e.target.value })}
                required
                placeholder={t('Họ')}
                className="field"
              />
            </div>
            <div>
              <label className="field-label">{t('Tên')}</label>
              <input
                type="text"
                value={form.lastName}
                onChange={(e) => setForm({ ...form, lastName: e.target.value })}
                required
                placeholder={t('Tên')}
                className="field"
              />
            </div>
          </div>
          <div>
            <label className="field-label">{t('Chức vụ')}</label>
            <input
              type="text"
              value={form.position}
              onChange={(e) => setForm({ ...form, position: e.target.value })}
              placeholder={t('VD: Kỹ sư phần mềm')}
              className="field"
            />
          </div>
          <div>
            <label className="field-label">{t('Phòng ban')}</label>
            <input
              type="text"
              value={form.department}
              onChange={(e) => setForm({ ...form, department: e.target.value })}
              placeholder={t('VD: IT, Kế toán, Nhân sự')}
              className="field"
            />
          </div>
          <GroupField
            value={form.group}
            onChange={(group) => setForm({ ...form, group })}
            items={employees}
            otherUrl="/api/projects"
            hint={t('Nhân viên chỉ thấy dự án cùng nhóm.')}
          />
          <div>
            <label className="field-label">{t('Kỹ năng')}</label>
            <textarea
              value={form.skills}
              onChange={(e) => setForm({ ...form, skills: e.target.value })}
              rows={2}
              placeholder={t('VD: Java, Spring Boot, PostgreSQL, React')}
              className="field-area"
            />
            <p className="text-xs text-slate-500 mt-1">{t('Quản lý nhập tự do, ngăn cách bởi dấu phẩy. AI sẽ dùng để đối chiếu khi gợi ý.')}</p>
          </div>
          <div className="flex gap-3 pt-2">
            <button
              type="button"
              onClick={() => setModalOpen(false)}
              className="btn-ghost flex-1"
            >
              {t('Hủy')}
            </button>
            <button
              type="submit"
              disabled={saving}
              className="btn-primary flex-1"
            >
              {saving ? t('Đang lưu...') : t('Lưu')}
            </button>
          </div>
        </form>
      </Modal>
    </div>
  )
}
