import { describe, it, expect, vi, beforeEach } from 'vitest'
import { render, screen, waitFor } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import api from '../api/axios'
import { AuthProvider } from '../context/AuthContext'
import { LanguageProvider } from '../context/LanguageContext'
import Projects from '../pages/Projects'
import Employees from '../pages/Employees'

const projects = [{ projectId: 1, name: 'Web bán hàng', startDate: '2026-12-01', status: 'ACTIVE', group: 'Nhóm Backend' }]
const employees = [{ employeeId: 7, firstName: 'An', lastName: 'Nguyễn', group: null }]

beforeEach(() => {
  vi.restoreAllMocks()
  localStorage.setItem('token', 't')
  localStorage.setItem('user', JSON.stringify({ username: 'm', email: 'm@x', role: 'MANAGER' }))
  vi.spyOn(api, 'get').mockImplementation(async (url) => ({
    data: { data: url === '/api/projects' ? projects : employees },
  }))
})

const show = (page) => render(<LanguageProvider><AuthProvider>{page}</AuthProvider></LanguageProvider>)

describe('chọn nhóm', () => {
  it('thêm dự án thì gửi kèm nhóm đã bỏ khoảng trắng thừa', async () => {
    const post = vi.spyOn(api, 'post').mockResolvedValue({ data: { data: {} } })
    const user = userEvent.setup()
    show(<Projects />)
    await user.click(await screen.findByRole('button', { name: /Thêm dự án/ }))
    await user.type(screen.getByPlaceholderText('Nhập tên dự án'), 'Dự án mới')
    await user.type(screen.getByLabelText('Nhóm'), ' Nhóm Backend ')
    await user.click(screen.getByRole('button', { name: 'Lưu' }))
    await waitFor(() => expect(post).toHaveBeenCalled())
    expect(post.mock.calls[0]).toEqual(['/api/projects', expect.objectContaining({ group: 'Nhóm Backend' })])
  })

  it('sửa nhân viên thì xếp được vào nhóm, có gợi ý nhóm sẵn có', async () => {
    const put = vi.spyOn(api, 'put').mockResolvedValue({ data: { data: {} } })
    const user = userEvent.setup()
    const { container } = show(<Employees />)
    await user.click(await screen.findByRole('button', { name: /Sửa/ }))
    await waitFor(() => expect(container.ownerDocument.querySelector('datalist option')?.value).toBe('Nhóm Backend'))
    await user.type(screen.getByLabelText('Nhóm'), 'Nhóm Backend')
    await user.click(screen.getByRole('button', { name: 'Lưu' }))
    await waitFor(() => expect(put).toHaveBeenCalled())
    expect(put.mock.calls[0]).toEqual(['/api/employees/7', expect.objectContaining({ group: 'Nhóm Backend' })])
  })
})
