import { useState } from 'react'
import { MdAdd, MdEdit, MdDelete } from 'react-icons/md'
import Modal from '../components/Modal'
import GroupField from '../components/GroupField'
import { useProjects } from '../hooks/useProjects'
import { useAuth } from '../context/AuthContext'
import { useTranslation } from '../context/LanguageContext'
import { EmptyState } from '../components/Illustrations'

const emptyForm = { name: '', description: '', startDate: '', endDate: '', status: 'ACTIVE', group: '' }

const statusConfig = {
  ACTIVE: { label: 'Hoạt động', cls: 'bg-green-100 text-green-700' },
  ON_TRACK: { label: 'Đúng tiến độ', cls: 'bg-green-100 text-green-700' },
  IN_PROGRESS: { label: 'Đang thực hiện', cls: 'bg-yellow-100 text-yellow-700' },
  COMPLETED: { label: 'Hoàn thành', cls: 'bg-gray-100 text-gray-600' },
  OVERDUE: { label: 'Quá hạn', cls: 'bg-red-100 text-red-600' },
}

function StatusBadge({ status }) {
  const { t } = useTranslation()
  const cfg = statusConfig[status] || { label: status, cls: 'bg-slate-100 text-slate-600' }
  return (
    <span className={`badge ${cfg.cls}`}>
      {statusConfig[status] ? t(cfg.label) : cfg.label}
    </span>
  )
}

export default function Projects() {
  const { user } = useAuth()
  const { t } = useTranslation()
  const isManager = ['MANAGER', 'ADMIN'].includes(user?.role)
  const { projects, loading, error: fetchError, createProject, updateProject, deleteProject } = useProjects()
  const [modalOpen, setModalOpen] = useState(false)
  const [editTarget, setEditTarget] = useState(null)
  const [form, setForm] = useState(emptyForm)
  const [saving, setSaving] = useState(false)
  const [error, setError] = useState('')

  const openAdd = () => {
    setEditTarget(null)
    setForm(emptyForm)
    setError('')
    setModalOpen(true)
  }

  const openEdit = (proj) => {
    setEditTarget(proj)
    setForm({
      name: proj.name || '',
      description: proj.description || '',
      startDate: proj.startDate ? proj.startDate.split('T')[0] : '',
      endDate: proj.endDate ? proj.endDate.split('T')[0] : '',
      status: proj.status || 'ACTIVE',
      group: proj.group || '',
    })
    setError('')
    setModalOpen(true)
  }

  const handleDelete = async (id) => {
    if (!window.confirm(t('Bạn có chắc muốn xóa dự án này?'))) return
    try {
      await deleteProject(id)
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
      const payload = {
        name: form.name,
        description: form.description || null,
        startDate: form.startDate || null,
        endDate: form.endDate || null,
        status: form.status,
        group: form.group.trim(),
      }
      if (editTarget) {
        await updateProject(editTarget.projectId ?? editTarget.id, payload)
      } else {
        await createProject(payload)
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
        <h1 className="page-title">{t('Dự án')}</h1>
        {isManager && (
          <button
            onClick={openAdd}
            className="btn-primary"
          >
            <MdAdd className="text-xl" /> {t('Thêm dự án')}
          </button>
        )}
      </div>

      {fetchError && (
        <div className="p-3 mb-4 bg-red-50 border border-red-200 text-red-600 rounded-lg text-sm">{fetchError}</div>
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
                <th>{t('Tên dự án')}</th>
                <th>{t('Mô tả')}</th>
                <th>{t('Nhóm')}</th>
                <th>{t('Ngày bắt đầu')}</th>
                <th>{t('Ngày kết thúc')}</th>
                <th>{t('Trạng thái')}</th>
                {isManager && (
                  <th>{t('Hành động')}</th>
                )}
              </tr>
            </thead>
            <tbody>
              {projects.length === 0 ? (
                <tr>
                  <td colSpan={isManager ? 7 : 6} className="py-4"><EmptyState text={t('Chưa có dự án nào.')} /></td>
                </tr>
              ) : (
                projects.map((proj, idx) => (
                  <tr key={proj.projectId ?? proj.id} className={idx % 2 === 0 ? 'bg-white hover:bg-slate-50' : 'bg-slate-50/60 hover:bg-slate-100'}>
                    <td className="min-w-[10rem] whitespace-normal font-medium text-slate-900">{proj.name}</td>
                    <td className="text-slate-600 max-w-[16rem] truncate">{proj.description}</td>
                    <td className="text-slate-600">{proj.group || '-'}</td>
                    <td className="text-slate-600">{proj.startDate ? proj.startDate.split('T')[0] : '-'}</td>
                    <td className="text-slate-600">{proj.endDate ? proj.endDate.split('T')[0] : '-'}</td>
                    <td><StatusBadge status={proj.status} /></td>
                    {isManager && (
                      <td>
                        <button
                          onClick={() => openEdit(proj)}
                          className="row-action text-brand-600 hover:text-brand-700 mr-4"
                        >
                          <MdEdit /> {t('Sửa')}
                        </button>
                        <button
                          onClick={() => handleDelete(proj.projectId ?? proj.id)}
                          className="row-action text-rose-500 hover:text-rose-700"
                        >
                          <MdDelete /> {t('Xóa')}
                        </button>
                      </td>
                    )}
                  </tr>
                ))
              )}
            </tbody>
          </table>
        )}
      </div>

      <Modal isOpen={modalOpen} onClose={() => setModalOpen(false)} title={editTarget ? t('Chỉnh sửa dự án') : t('Thêm dự án mới')}>
        <form onSubmit={handleSave} className="space-y-4">
          {error && <div className="p-3 bg-red-50 border border-red-200 text-red-600 rounded-lg text-sm">{error}</div>}
          <div>
            <label className="field-label">{t('Tên dự án')}</label>
            <input
              type="text"
              value={form.name}
              onChange={(e) => setForm({ ...form, name: e.target.value })}
              required
              placeholder={t('Nhập tên dự án')}
              className="field"
            />
          </div>
          <div>
            <label className="field-label">{t('Mô tả')}</label>
            <textarea
              value={form.description}
              onChange={(e) => setForm({ ...form, description: e.target.value })}
              rows={3}
              placeholder={t('Mô tả ngắn về dự án')}
              className="field-area"
            />
          </div>
          <div className="grid grid-cols-2 gap-4">
            <div>
              <label className="field-label">{t('Ngày bắt đầu')}</label>
              <input
                type="date"
                value={form.startDate}
                onChange={(e) => setForm({ ...form, startDate: e.target.value })}
                className="field"
              />
            </div>
            <div>
              <label className="field-label">{t('Ngày kết thúc')}</label>
              <input
                type="date"
                value={form.endDate}
                onChange={(e) => setForm({ ...form, endDate: e.target.value })}
                className="field"
              />
            </div>
          </div>
          <GroupField
            value={form.group}
            onChange={(group) => setForm({ ...form, group })}
            items={projects}
            otherUrl="/api/employees"
            hint={t('Chỉ nhân viên cùng nhóm mới thấy dự án này. Để trống thì chỉ quản lý thấy.')}
          />
          <div>
            <label className="field-label">{t('Trạng thái')}</label>
            <select
              value={form.status}
              onChange={(e) => setForm({ ...form, status: e.target.value })}
              className="field"
            >
              <option value="ACTIVE">{t('Hoạt động')}</option>
              <option value="ON_TRACK">{t('Đúng tiến độ')}</option>
              <option value="IN_PROGRESS">{t('Đang thực hiện')}</option>
              <option value="COMPLETED">{t('Hoàn thành')}</option>
              <option value="OVERDUE">{t('Quá hạn')}</option>
            </select>
          </div>
          <div className="flex gap-3 pt-2">
            <button type="button" onClick={() => setModalOpen(false)} className="btn-ghost flex-1">{t('Hủy')}</button>
            <button type="submit" disabled={saving} className="btn-primary flex-1">
              {saving ? t('Đang lưu...') : t('Lưu')}
            </button>
          </div>
        </form>
      </Modal>
    </div>
  )
}
