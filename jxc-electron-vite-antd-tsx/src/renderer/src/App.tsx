import { useEffect, useState } from 'react'
import { Table, Input, Space, Typography, message } from 'antd'

type InvRow = {
  warehouse_id: number
  bin_id: number
  sku_id: number
  sku_code?: string | null
  sku_name?: string | null
  brand?: string | null
  category?: string | null
  uom_code?: string | null
  batch_id?: string | null
  lpn?: string | null
  quality_status: string
  qty_physical: number
  qty_reserved: number
  qty_available: number
}

function App(): React.JSX.Element {
  const [loading, setLoading] = useState(false)
  const [data, setData] = useState<InvRow[]>([])
  const [sku, setSku] = useState('')
  const [wh, setWh] = useState('')

  const fetchInv = async (): Promise<void> => {
    try {
      setLoading(true)
      const p = new URLSearchParams()
      if (sku) p.set('sku_id', sku)
      if (wh) p.set('warehouse_id', wh)
      const resp = await fetch(`http://localhost:8080/v1/inventory?${p.toString()}`, {
        headers: { 'X-Request-ID': `${Date.now().toString(16)}` }
      })
      const json = await resp.json()
      if (!resp.ok) throw new Error(json?.message || '请求失败')
      setData(json?.data?.items || [])
    } catch (e: any) {
      console.error(e)
      message.error(e.message || '加载失败')
    } finally {
      setLoading(false)
    }
  }

  useEffect(() => {
    fetchInv()
  }, [])

  return (
    <div style={{ padding: 16 }}>
      <Typography.Title level={4}>库存查询（只读）</Typography.Title>
      <Space style={{ marginBottom: 12 }}>
        <Input placeholder="SKU ID" value={sku} onChange={(e) => setSku(e.target.value)} allowClear />
        <Input placeholder="仓库ID" value={wh} onChange={(e) => setWh(e.target.value)} allowClear />
        <a onClick={fetchInv}>查询</a>
      </Space>
      <Table
        rowKey={(r) => `${r.warehouse_id}-${r.bin_id}-${r.sku_id}-${r.batch_id ?? ''}-${r.lpn ?? ''}`}
        loading={loading}
        dataSource={data}
        pagination={{ pageSize: 10 }}
        columns={[
          { title: '仓库', dataIndex: 'warehouse_id' },
          { title: '库位', dataIndex: 'bin_id' },
          { title: 'SKU', dataIndex: 'sku_id' },
          { title: 'SKU编码', dataIndex: 'sku_code' },
          { title: '名称', dataIndex: 'sku_name' },
          { title: '品牌', dataIndex: 'brand' },
          { title: '分类', dataIndex: 'category' },
          { title: '单位', dataIndex: 'uom_code' },
          { title: '批次', dataIndex: 'batch_id' },
          { title: 'LPN', dataIndex: 'lpn' },
          { title: '质量', dataIndex: 'quality_status' },
          { title: '物理', dataIndex: 'qty_physical' },
          { title: '预留', dataIndex: 'qty_reserved' },
          { title: '可用', dataIndex: 'qty_available' }
        ]}
      />
    </div>
  )
}

export default App
