import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import tailwindConfig from '../../tailwind.config.js'

// Font thiếu chữ có dấu thì trình duyệt mượn font khác cho từng chữ, dòng chữ bị so le.
describe('main font', () => {
  const main = readFileSync('src/main.jsx', 'utf8')
  const family = tailwindConfig.theme.extend.fontFamily.sans[0].replaceAll('"', '')
  const pkg = `@fontsource-variable/${family.replace(' Variable', '').toLowerCase().replaceAll(' ', '-')}`

  it('is loaded by main.jsx', () => {
    expect(main).toContain(`'${pkg}'`)
  })

  it('ships the Vietnamese subset', () => {
    expect(readFileSync(`node_modules/${pkg}/index.css`, 'utf8')).toContain('vietnamese-wght-normal')
  })
})
