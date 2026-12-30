import { useEffect, useId, useState } from 'react'
import api from '../api/axios'
import { useTranslation } from '../context/LanguageContext'

/**
 * Ô nhập nhóm, gợi ý các nhóm đã có ở dự án lẫn nhân viên. Backend so khớp nguyên văn tên nhóm
 * nên chọn từ gợi ý sẽ tránh gõ lệch.
 *
 * items: danh sách trang đang có sẵn; otherUrl: nơi lấy danh sách còn lại.
 */
export default function GroupField({ value, onChange, hint, items, otherUrl }) {
  const { t } = useTranslation()
  const id = useId()
  const [others, setOthers] = useState([])

  useEffect(() => {
    let active = true
    api.get(otherUrl)
      .then((res) => { if (active) setOthers(res.data?.data ?? []) })
      .catch(() => { /* thiếu gợi ý thì vẫn gõ tay được */ })
    return () => { active = false }
  }, [otherUrl])

  const names = [...items, ...others].map((x) => x.group?.trim()).filter(Boolean)
  const groups = [...new Set(names)].sort((x, y) => x.localeCompare(y, 'vi'))

  return (
    <div>
      <label htmlFor={id} className="field-label">{t('Nhóm')}</label>
      <input
        id={id}
        type="text"
        list={`${id}-list`}
        maxLength={100}
        value={value}
        onChange={(e) => onChange(e.target.value)}
        placeholder={t('VD: Nhóm Backend')}
        className="field"
      />
      <datalist id={`${id}-list`}>
        {groups.map((g) => <option key={g} value={g} />)}
      </datalist>
      <p className="text-xs text-slate-500 mt-1">{hint}</p>
    </div>
  )
}
