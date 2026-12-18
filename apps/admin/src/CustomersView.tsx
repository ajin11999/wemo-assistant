import { useCallback, useEffect, useMemo, useState } from 'react';
import {
  ActionIcon,
  Alert,
  Badge,
  Button,
  Card,
  Divider,
  Drawer,
  Group,
  Modal,
  NumberInput,
  Paper,
  Progress,
  ScrollArea,
  SegmentedControl,
  Select,
  SimpleGrid,
  Stack,
  Switch,
  Table,
  Tabs,
  Text,
  Textarea,
  TextInput,
  ThemeIcon,
  Title,
} from '@mantine/core';
import {
  IconBike,
  IconChartBar,
  IconClipboardList,
  IconEdit,
  IconEye,
  IconPackage,
  IconPlus,
  IconSearch,
  IconShieldCheck,
  IconTrash,
  IconUser,
  IconX,
} from '@tabler/icons-react';
import { api } from './api';
import {
  ConfirmModal,
  EmptyState,
  MAINTENANCE_CATEGORIES,
  PageHeader,
  calculateWarrantyExpiry,
  formatCategory,
  formatDateShort,
  formatIdr,
  formatMachineLabel,
  fromDateInputValue,
  toDateInputValue,
  warrantyBadgeInfo,
} from './components/UiHelpers';
import { notifyError, notifySuccess } from './notify';
import type {
  BrandStats,
  Customer,
  CustomerVehicle,
  ExpiringWarrantyItem,
  Machine,
  MachineColor,
  MaintenanceItem,
  MaintenanceItemCategory,
  MaintenanceRecord,
  RecordWithItems,
  SearchResult,
  VehicleListRow,
  WarrantyPeriodUnit,
} from './types';

type TabType = 'customers' | 'vehicles' | 'records' | 'insights';

type DeleteTarget =
  | { kind: 'customer'; id: string; label: string }
  | { kind: 'vehicle'; id: string; label: string }
  | { kind: 'record'; id: string; label: string }
  | { kind: 'item'; id: string; label: string };

type ItemFormState = {
  id?: string;
  category: MaintenanceItemCategory;
  partId: string | null;
  partNumber: string;
  brand: string;
  quantity: number;
  unitPrice: number | string;
  hasWarranty: boolean;
  warrantyPeriodValue: number | string;
  warrantyPeriodUnit: WarrantyPeriodUnit;
  warrantyStartDate: number | null;
  warrantyNotes: string;
  notes: string;
};

function defaultItemForm(): ItemFormState {
  return {
    category: 'other',
    partId: null,
    partNumber: '',
    brand: '',
    quantity: 1,
    unitPrice: '',
    hasWarranty: false,
    warrantyPeriodValue: 3,
    warrantyPeriodUnit: 'months',
    warrantyStartDate: Date.now(),
    warrantyNotes: '',
    notes: '',
  };
}

function vehicleDisplayLabel(v: CustomerVehicle, machines: Machine[]): string {
  const m = machines.find((x) => x.id === v.machineId);
  const mName = m ? `${m.brand} ${m.model}` : 'Unknown machine';
  const parts = [v.nickname, mName, v.licensePlate].filter(Boolean);
  return parts.join(' · ');
}

export function CustomersView() {
  const [tab, setTab] = useState<TabType>('customers');
  const [customers, setCustomers] = useState<Customer[]>([]);
  const [machines, setMachines] = useState<Machine[]>([]);
  const [search, setSearch] = useState('');

  // Selected Customer detail
  const [selectedCustomer, setSelectedCustomer] = useState<
    (Customer & { vehicles: CustomerVehicle[]; records: RecordWithItems[] }) | null
  >(null);

  // Vehicles tab
  const [allVehicles, setAllVehicles] = useState<VehicleListRow[]>([]);
  const [vehicleSearch, setVehicleSearch] = useState('');

  // Records tab
  const [allRecords, setAllRecords] = useState<(MaintenanceRecord & { customerName: string })[]>([]);
  const [recordSearch, setRecordSearch] = useState('');
  const [recordTypeFilter, setRecordTypeFilter] = useState<string>('all');

  // Insights tab (Warranties + Brand Stats)
  const [warrantyDays, setWarrantyDays] = useState<string>('30');
  const [expiringWarranties, setExpiringWarranties] = useState<ExpiringWarrantyItem[]>([]);
  const [brandStats, setBrandStats] = useState<BrandStats[]>([]);
  const [insightsLoading, setInsightsLoading] = useState(false);

  // Record Detail Drawer (shows Maintenance Items & Warranties!)
  const [drawerRecord, setDrawerRecord] = useState<RecordWithItems | null>(null);
  const [drawerLoading, setDrawerLoading] = useState(false);

  // Modals
  const [customerModalOpen, setCustomerModalOpen] = useState(false);
  const [customerForm, setCustomerForm] = useState<Partial<Customer>>({});
  const [savingCustomer, setSavingCustomer] = useState(false);

  const [vehicleModalOpen, setVehicleModalOpen] = useState(false);
  const [editingVehicleId, setEditingVehicleId] = useState<string | null>(null);
  const [vehicleForm, setVehicleForm] = useState<Partial<CustomerVehicle>>({});
  const [machineColors, setMachineColors] = useState<MachineColor[]>([]);
  const [savingVehicle, setSavingVehicle] = useState(false);

  const [recordModalOpen, setRecordModalOpen] = useState(false);
  const [editingRecordId, setEditingRecordId] = useState<string | null>(null);
  const [recordForm, setRecordForm] = useState<{
    customerId: string;
    customerVehicleId: string | null;
    type: 'service' | 'purchase';
    date: number | null;
    description: string;
    invoiceNumber: string;
    totalAmount: number | string;
    notes: string;
  }>({
    customerId: '',
    customerVehicleId: null,
    type: 'service',
    date: Date.now(),
    description: '',
    invoiceNumber: '',
    totalAmount: '',
    notes: '',
  });
  const [recordVehicles, setRecordVehicles] = useState<CustomerVehicle[]>([]);
  const [savingRecord, setSavingRecord] = useState(false);

  // Item Modal (inside Record Detail Drawer)
  const [itemModalOpen, setItemModalOpen] = useState(false);
  const [itemForm, setItemForm] = useState<ItemFormState>(defaultItemForm());
  const [savingItem, setSavingItem] = useState(false);
  const [partQuery, setPartQuery] = useState('');
  const [partResults, setPartResults] = useState<SearchResult[]>([]);
  const [partSearching, setPartSearching] = useState(false);

  // Delete confirmation modal
  const [deleteTarget, setDeleteTarget] = useState<DeleteTarget | null>(null);
  const [deleting, setDeleting] = useState(false);

  const refreshCustomers = useCallback(async () => {
    try {
      const data = await api.listCustomers();
      data.sort((a, b) => (b.updatedAt ?? 0) - (a.updatedAt ?? 0));
      setCustomers(data);
    } catch (e) {
      notifyError('Failed to load customers', e instanceof Error ? e.message : String(e));
    }
  }, []);

  const refreshMachines = useCallback(async () => {
    try {
      const m = await api.listMachines();
      m.sort((a, b) => `${a.brand} ${a.model}`.localeCompare(`${b.brand} ${b.model}`));
      setMachines(m);
    } catch (e) {
      notifyError('Could not load machines', e instanceof Error ? e.message : String(e));
    }
  }, []);

  const refreshVehicles = useCallback(async () => {
    try {
      setAllVehicles(await api.listVehicles(vehicleSearch.trim() || undefined));
    } catch (e) {
      notifyError('Failed to load vehicles', e instanceof Error ? e.message : String(e));
    }
  }, [vehicleSearch]);

  const refreshRecords = useCallback(async () => {
    try {
      const [recs, custs] = await Promise.all([
        api.listRecords({ type: recordTypeFilter === 'all' ? undefined : recordTypeFilter }),
        api.listCustomers(),
      ]);
      const custMap = new Map(custs.map((c) => [c.id, c.name]));
      const enriched = recs
        .map((r) => ({ ...r, customerName: custMap.get(r.customerId) ?? 'Unknown customer' }))
        .sort((a, b) => new Date(b.date).getTime() - new Date(a.date).getTime());
      setAllRecords(enriched);
    } catch (e) {
      notifyError('Failed to load records', e instanceof Error ? e.message : String(e));
    }
  }, [recordTypeFilter]);

  const refreshInsights = useCallback(async () => {
    setInsightsLoading(true);
    try {
      const [wRes, bRes] = await Promise.all([
        api.getExpiringWarranties(Number(warrantyDays) || 30, 100),
        api.getBrandStats(15),
      ]);
      setExpiringWarranties(wRes.expiring);
      setBrandStats(bRes.brands);
    } catch (e) {
      notifyError('Failed to load warranty & brand insights', e instanceof Error ? e.message : String(e));
    } finally {
      setInsightsLoading(false);
    }
  }, [warrantyDays]);

  useEffect(() => {
    void refreshCustomers();
    void refreshMachines();
  }, [refreshCustomers, refreshMachines]);

  useEffect(() => {
    if (tab === 'vehicles') void refreshVehicles();
    if (tab === 'records') void refreshRecords();
    if (tab === 'insights') void refreshInsights();
  }, [tab, refreshVehicles, refreshRecords, refreshInsights]);

  // Load colors whenever Vehicle modal's machine changes
  useEffect(() => {
    if (!vehicleModalOpen || !vehicleForm.machineId) {
      setMachineColors([]);
      return;
    }
    api
      .listColors(vehicleForm.machineId)
      .then(setMachineColors)
      .catch(() => setMachineColors([]));
  }, [vehicleModalOpen, vehicleForm.machineId]);

  // Load vehicles for selected customer in Record modal
  useEffect(() => {
    if (!recordModalOpen || !recordForm.customerId) {
      setRecordVehicles([]);
      return;
    }
    api
      .getCustomerVehicles(recordForm.customerId)
      .then(setRecordVehicles)
      .catch(() => setRecordVehicles([]));
  }, [recordModalOpen, recordForm.customerId]);

  const loadCustomerDetails = useCallback(async (customerId: string) => {
    try {
      const [customer, vehicles, records] = await Promise.all([
        api.getCustomer(customerId),
        api.getCustomerVehicles(customerId),
        api.getCustomerRecords(customerId),
      ]);
      const enrichedRecords = await Promise.all(
        records
          .sort((a, b) => new Date(b.date).getTime() - new Date(a.date).getTime())
          .map(async (r) => ({ ...r, items: await api.getRecordItems(r.id) }) as RecordWithItems),
      );
      setSelectedCustomer({ ...customer, vehicles, records: enrichedRecords });
    } catch (e) {
      notifyError('Failed to load customer details', e instanceof Error ? e.message : String(e));
    }
  }, []);

  const openRecordDrawer = useCallback(
    async (recordId: string) => {
      setDrawerLoading(true);
      try {
        const [rec, items] = await Promise.all([api.getRecord(recordId), api.getRecordItems(recordId)]);
        const [cust, veh] = await Promise.all([
          api.getCustomer(rec.customerId).catch(() => undefined),
          rec.customerVehicleId ? api.getVehicle(rec.customerVehicleId).catch(() => undefined) : Promise.resolve(undefined),
        ]);
        setDrawerRecord({ ...rec, items, customer: cust, vehicle: veh });
      } catch (e) {
        notifyError('Could not load record details', e instanceof Error ? e.message : String(e));
      } finally {
        setDrawerLoading(false);
      }
    },
    [],
  );

  // --- Open modals ---
  function openCustomerModal(customer?: Customer) {
    setCustomerForm(
      customer
        ? {
            id: customer.id,
            name: customer.name,
            phone: customer.phone ?? '',
            phoneAlt: customer.phoneAlt ?? '',
            email: customer.email ?? '',
            address: customer.address ?? '',
            tag: customer.tag ?? '',
            notes: customer.notes ?? '',
          }
        : { name: '', phone: '', phoneAlt: '', email: '', address: '', tag: '', notes: '' },
    );
    setCustomerModalOpen(true);
  }

  function openVehicleModal(vehicle?: CustomerVehicle, presetCustomerId?: string) {
    setEditingVehicleId(vehicle?.id ?? null);
    setVehicleForm(
      vehicle
        ? {
            customerId: vehicle.customerId,
            machineId: vehicle.machineId,
            licensePlate: vehicle.licensePlate ?? '',
            frameNumber: vehicle.frameNumber ?? '',
            colorId: vehicle.colorId ?? '',
            year: vehicle.year ?? null,
            nickname: vehicle.nickname ?? '',
            notes: vehicle.notes ?? '',
          }
        : {
            customerId: presetCustomerId ?? selectedCustomer?.id ?? '',
            machineId: '',
            licensePlate: '',
            frameNumber: '',
            colorId: '',
            year: null,
            nickname: '',
            notes: '',
          },
    );
    setVehicleModalOpen(true);
  }

  function openRecordModal(record?: MaintenanceRecord, presetCustomerId?: string, presetVehicleId?: string | null) {
    setEditingRecordId(record?.id ?? null);
    if (record) {
      const ms = typeof record.date === 'string' ? new Date(record.date).getTime() : record.date;
      setRecordForm({
        customerId: record.customerId,
        customerVehicleId: record.customerVehicleId ?? null,
        type: record.type,
        date: Number.isNaN(ms) ? Date.now() : ms,
        description: record.description,
        invoiceNumber: record.invoiceNumber ?? '',
        totalAmount: record.totalAmount ?? '',
        notes: record.notes ?? '',
      });
    } else {
      setRecordForm({
        customerId: presetCustomerId ?? selectedCustomer?.id ?? '',
        customerVehicleId: presetVehicleId ?? null,
        type: 'service',
        date: Date.now(),
        description: '',
        invoiceNumber: '',
        totalAmount: '',
        notes: '',
      });
    }
    setRecordModalOpen(true);
  }

  function openItemModal(item?: MaintenanceItem) {
    setPartQuery('');
    setPartResults([]);
    if (item) {
      const startMs = item.warrantyStartDate
        ? typeof item.warrantyStartDate === 'string'
          ? new Date(item.warrantyStartDate).getTime()
          : item.warrantyStartDate
        : Date.now();
      setItemForm({
        id: item.id,
        category: item.category,
        partId: item.partId ?? null,
        partNumber: item.partNumber ?? '',
        brand: item.brand ?? '',
        quantity: item.quantity || 1,
        unitPrice: item.unitPrice ?? '',
        hasWarranty: Boolean(item.hasWarranty),
        warrantyPeriodValue: item.warrantyPeriodValue ?? 3,
        warrantyPeriodUnit: item.warrantyPeriodUnit ?? 'months',
        warrantyStartDate: Number.isNaN(startMs) ? Date.now() : startMs,
        warrantyNotes: item.warrantyNotes ?? '',
        notes: item.notes ?? '',
      });
    } else {
      setItemForm(defaultItemForm());
    }
    setItemModalOpen(true);
  }

  // --- Save handlers ---
  async function saveCustomer() {
    const name = customerForm.name?.trim();
    if (!name) {
      notifyError('Customer name is required');
      return;
    }
    setSavingCustomer(true);
    try {
      const payload = {
        name,
        phone: customerForm.phone?.trim() || null,
        phoneAlt: customerForm.phoneAlt?.trim() || null,
        email: customerForm.email?.trim() || null,
        address: customerForm.address?.trim() || null,
        tag: customerForm.tag?.trim() || null,
        notes: customerForm.notes?.trim() || null,
      };
      if (customerForm.id) {
        await api.updateCustomer(customerForm.id, payload);
        notifySuccess('Customer updated', name);
        if (selectedCustomer?.id === customerForm.id) {
          await loadCustomerDetails(customerForm.id);
        }
      } else {
        const created = await api.createCustomer(payload);
        notifySuccess('Customer created', name);
        await loadCustomerDetails(created.id);
      }
      setCustomerModalOpen(false);
      await refreshCustomers();
    } catch (e) {
      notifyError('Failed to save customer', e instanceof Error ? e.message : String(e));
    } finally {
      setSavingCustomer(false);
    }
  }

  async function saveVehicle() {
    if (!vehicleForm.customerId) {
      notifyError('Please select a customer');
      return;
    }
    if (!vehicleForm.machineId) {
      notifyError('Please select a motorcycle / machine');
      return;
    }
    setSavingVehicle(true);
    try {
      const payload = {
        machineId: vehicleForm.machineId,
        licensePlate: vehicleForm.licensePlate?.trim() || null,
        frameNumber: vehicleForm.frameNumber?.trim() || null,
        colorId: vehicleForm.colorId?.trim() || null,
        year: typeof vehicleForm.year === 'number' ? vehicleForm.year : null,
        nickname: vehicleForm.nickname?.trim() || null,
        notes: vehicleForm.notes?.trim() || null,
      };
      if (editingVehicleId) {
        await api.updateVehicle(editingVehicleId, { ...payload, customerId: vehicleForm.customerId });
        notifySuccess('Vehicle updated');
      } else {
        await api.createCustomerVehicle(vehicleForm.customerId, payload);
        notifySuccess('Vehicle added');
      }
      setVehicleModalOpen(false);
      await refreshCustomers();
      if (tab === 'vehicles') await refreshVehicles();
      if (selectedCustomer?.id === vehicleForm.customerId) {
        await loadCustomerDetails(selectedCustomer.id);
      }
    } catch (e) {
      notifyError('Failed to save vehicle', e instanceof Error ? e.message : String(e));
    } finally {
      setSavingVehicle(false);
    }
  }

  async function saveRecord() {
    if (!recordForm.customerId) {
      notifyError('Please select a customer');
      return;
    }
    if (!recordForm.description.trim()) {
      notifyError('Description is required');
      return;
    }
    setSavingRecord(true);
    try {
      const payload = {
        customerId: recordForm.customerId,
        customerVehicleId: recordForm.customerVehicleId || null,
        type: recordForm.type,
        date: recordForm.date ?? Date.now(),
        description: recordForm.description.trim(),
        invoiceNumber: recordForm.invoiceNumber.trim() || null,
        totalAmount: typeof recordForm.totalAmount === 'number' ? recordForm.totalAmount : null,
        notes: recordForm.notes.trim() || null,
      };
      let savedId = editingRecordId;
      if (editingRecordId) {
        await api.updateRecord(editingRecordId, payload);
        notifySuccess('Record updated');
      } else {
        const created = await api.createRecord(payload);
        savedId = created.id;
        notifySuccess('Record created', 'You can now add parts & warranty items to this record.');
      }
      setRecordModalOpen(false);
      await refreshCustomers();
      if (tab === 'records') await refreshRecords();
      if (selectedCustomer?.id === recordForm.customerId) {
        await loadCustomerDetails(selectedCustomer.id);
      }
      if (savedId) {
        await openRecordDrawer(savedId);
      }
    } catch (e) {
      notifyError('Failed to save record', e instanceof Error ? e.message : String(e));
    } finally {
      setSavingRecord(false);
    }
  }

  async function searchCatalogForItem() {
    if (!partQuery.trim()) return;
    setPartSearching(true);
    try {
      const { results } = await api.searchParts(partQuery.trim());
      setPartResults(results.slice(0, 8));
    } catch (e) {
      notifyError('Catalog search failed', e instanceof Error ? e.message : String(e));
    } finally {
      setPartSearching(false);
    }
  }

  async function saveItem() {
    if (!drawerRecord) return;
    const periodVal = typeof itemForm.warrantyPeriodValue === 'number' ? itemForm.warrantyPeriodValue : null;
    if (itemForm.hasWarranty && (!periodVal || periodVal <= 0)) {
      notifyError('Enter a valid warranty duration (greater than 0)');
      return;
    }
    const startMs = itemForm.hasWarranty ? itemForm.warrantyStartDate ?? Date.now() : null;
    const expiryMs = itemForm.hasWarranty
      ? calculateWarrantyExpiry(startMs, periodVal, itemForm.warrantyPeriodUnit)
      : null;

    setSavingItem(true);
    try {
      const payload = {
        category: itemForm.category,
        partId: itemForm.partId,
        partNumber: itemForm.partNumber.trim() || null,
        brand: itemForm.brand.trim() || null,
        quantity: itemForm.quantity > 0 ? itemForm.quantity : 1,
        unitPrice: typeof itemForm.unitPrice === 'number' ? itemForm.unitPrice : null,
        hasWarranty: itemForm.hasWarranty,
        warrantyPeriodValue: itemForm.hasWarranty ? periodVal : null,
        warrantyPeriodUnit: itemForm.hasWarranty ? itemForm.warrantyPeriodUnit : null,
        warrantyStartDate: startMs,
        warrantyExpiryDate: expiryMs,
        warrantyNotes: itemForm.hasWarranty ? itemForm.warrantyNotes.trim() || null : null,
        notes: itemForm.notes.trim() || null,
      };
      if (itemForm.id) {
        await api.updateItem(itemForm.id, payload);
        notifySuccess('Item updated');
      } else {
        await api.createItem(drawerRecord.id, payload);
        notifySuccess('Item added to record');
      }
      setItemModalOpen(false);
      await openRecordDrawer(drawerRecord.id);
      if (selectedCustomer) await loadCustomerDetails(selectedCustomer.id);
      if (tab === 'insights') await refreshInsights();
    } catch (e) {
      notifyError('Failed to save item', e instanceof Error ? e.message : String(e));
    } finally {
      setSavingItem(false);
    }
  }

  async function executeDelete() {
    if (!deleteTarget) return;
    setDeleting(true);
    try {
      if (deleteTarget.kind === 'customer') {
        await api.deleteCustomer(deleteTarget.id);
        notifySuccess('Customer deleted');
        if (selectedCustomer?.id === deleteTarget.id) setSelectedCustomer(null);
        await refreshCustomers();
      } else if (deleteTarget.kind === 'vehicle') {
        await api.deleteVehicle(deleteTarget.id);
        notifySuccess('Vehicle deleted');
        await refreshCustomers();
        if (tab === 'vehicles') await refreshVehicles();
        if (selectedCustomer) await loadCustomerDetails(selectedCustomer.id);
      } else if (deleteTarget.kind === 'record') {
        await api.deleteRecord(deleteTarget.id);
        notifySuccess('Record deleted');
        if (drawerRecord?.id === deleteTarget.id) setDrawerRecord(null);
        await refreshCustomers();
        if (tab === 'records') await refreshRecords();
        if (selectedCustomer) await loadCustomerDetails(selectedCustomer.id);
      } else if (deleteTarget.kind === 'item') {
        await api.deleteItem(deleteTarget.id);
        notifySuccess('Item removed');
        if (drawerRecord) await openRecordDrawer(drawerRecord.id);
        if (selectedCustomer) await loadCustomerDetails(selectedCustomer.id);
        if (tab === 'insights') await refreshInsights();
      }
      setDeleteTarget(null);
    } catch (e) {
      notifyError('Delete failed', e instanceof Error ? e.message : String(e));
    } finally {
      setDeleting(false);
    }
  }

  const filteredCustomers = useMemo(() => {
    if (!search.trim()) return customers;
    const terms = search.toLowerCase().split(/\s+/).filter(Boolean);
    return customers.filter((c) => {
      const hay = `${c.name} ${c.phone ?? ''} ${c.phoneAlt ?? ''} ${c.email ?? ''} ${c.tag ?? ''} ${c.address ?? ''}`.toLowerCase();
      return terms.every((t) => hay.includes(t));
    });
  }, [customers, search]);

  const filteredRecords = useMemo(() => {
    if (!recordSearch.trim()) return allRecords;
    const terms = recordSearch.toLowerCase().split(/\s+/).filter(Boolean);
    return allRecords.filter((r) => {
      const hay = `${r.customerName} ${r.description} ${r.invoiceNumber ?? ''} ${r.type}`.toLowerCase();
      return terms.every((t) => hay.includes(t));
    });
  }, [allRecords, recordSearch]);

  const previewExpiryMs = itemForm.hasWarranty
    ? calculateWarrantyExpiry(
        itemForm.warrantyStartDate,
        typeof itemForm.warrantyPeriodValue === 'number' ? itemForm.warrantyPeriodValue : null,
        itemForm.warrantyPeriodUnit,
      )
    : null;

  const maxBrandCount = brandStats.reduce((max, b) => Math.max(max, b.count), 1);

  return (
    <Stack gap="md">
      <PageHeader
        title="Workshop CRM"
        description="Manage customers, their motorcycles, service/purchase history, parts warranty tracking, and brand usage."
        actions={
          <>
            <Button variant="default" leftSection={<IconClipboardList size={16} />} onClick={() => openRecordModal()}>
              New Record
            </Button>
            <Button leftSection={<IconPlus size={16} />} onClick={() => openCustomerModal()}>
              New Customer
            </Button>
          </>
        }
      />

      <Tabs value={tab} onChange={(v) => setTab((v as TabType) ?? 'customers')} keepMounted={false}>
        <Tabs.List>
          <Tabs.Tab value="customers" leftSection={<IconUser size={16} />}>
            Customers ({customers.length})
          </Tabs.Tab>
          <Tabs.Tab value="vehicles" leftSection={<IconBike size={16} />}>
            Vehicles
          </Tabs.Tab>
          <Tabs.Tab value="records" leftSection={<IconClipboardList size={16} />}>
            Records
          </Tabs.Tab>
          <Tabs.Tab value="insights" leftSection={<IconShieldCheck size={16} />}>
            Warranties &amp; Stats
          </Tabs.Tab>
        </Tabs.List>

        {/* --- CUSTOMERS TAB --- */}
        <Tabs.Panel value="customers" pt="md">
          <Stack gap="md">
            <TextInput
              placeholder="Search customers by name, phone, email, address, or tag…"
              value={search}
              onChange={(e) => setSearch(e.currentTarget.value)}
              leftSection={<IconSearch size={16} />}
            />

            <Card withBorder p={0}>
              <Table.ScrollContainer minWidth={650}>
                <Table striped highlightOnHover>
                  <Table.Thead>
                    <Table.Tr>
                      <Table.Th>Customer</Table.Th>
                      <Table.Th>Phone</Table.Th>
                      <Table.Th>Tag</Table.Th>
                      <Table.Th w={90}>Vehicles</Table.Th>
                      <Table.Th w={90}>Records</Table.Th>
                      <Table.Th w={90}>Actions</Table.Th>
                    </Table.Tr>
                  </Table.Thead>
                  <Table.Tbody>
                    {filteredCustomers.length === 0 ? (
                      <Table.Tr>
                        <Table.Td colSpan={6}>
                          <EmptyState
                            icon={<IconUser size={24} />}
                            title={customers.length === 0 ? 'No customers yet' : 'No matching customers'}
                            description={
                              customers.length === 0
                                ? 'Create your first customer to track their bikes, service history, and warranties.'
                                : `No customer matched “${search.trim()}”.`
                            }
                            action={
                              customers.length === 0 ? (
                                <Button size="xs" leftSection={<IconPlus size={14} />} onClick={() => openCustomerModal()}>
                                  Add Customer
                                </Button>
                              ) : undefined
                            }
                          />
                        </Table.Td>
                      </Table.Tr>
                    ) : (
                      filteredCustomers.map((c) => (
                        <Table.Tr
                          key={c.id}
                          className={selectedCustomer?.id === c.id ? 'row-selected' : undefined}
                          onClick={() => void loadCustomerDetails(c.id)}
                          style={{ cursor: 'pointer' }}
                        >
                          <Table.Td>
                            <Text fw={500}>{c.name}</Text>
                            {c.email && (
                              <Text size="xs" c="dimmed">
                                {c.email}
                              </Text>
                            )}
                          </Table.Td>
                          <Table.Td>{c.phone || '—'}</Table.Td>
                          <Table.Td>{c.tag ? <Badge variant="light">{c.tag}</Badge> : '—'}</Table.Td>
                          <Table.Td>{c.vehiclesCount ?? 0}</Table.Td>
                          <Table.Td>{c.recordsCount ?? 0}</Table.Td>
                          <Table.Td>
                            <Group gap={4} wrap="nowrap">
                              <ActionIcon
                                size="sm"
                                variant="subtle"
                                aria-label="Edit customer"
                                onClick={(e) => {
                                  e.stopPropagation();
                                  openCustomerModal(c);
                                }}
                              >
                                <IconEdit size={15} />
                              </ActionIcon>
                              <ActionIcon
                                size="sm"
                                variant="subtle"
                                color="red"
                                aria-label="Delete customer"
                                onClick={(e) => {
                                  e.stopPropagation();
                                  setDeleteTarget({ kind: 'customer', id: c.id, label: c.name });
                                }}
                              >
                                <IconTrash size={15} />
                              </ActionIcon>
                            </Group>
                          </Table.Td>
                        </Table.Tr>
                      ))
                    )}
                  </Table.Tbody>
                </Table>
              </Table.ScrollContainer>
            </Card>

            {selectedCustomer && (
              <Card withBorder>
                <Stack gap="md">
                  <Group justify="space-between" align="flex-start" wrap="wrap">
                    <div>
                      <Group gap="xs">
                        <Title order={4}>{selectedCustomer.name}</Title>
                        {selectedCustomer.tag && <Badge variant="light">{selectedCustomer.tag}</Badge>}
                      </Group>
                      <Text size="xs" c="dimmed">
                        {[selectedCustomer.phone, selectedCustomer.phoneAlt, selectedCustomer.email]
                          .filter(Boolean)
                          .join(' · ') || 'No contact info'}
                      </Text>
                      {selectedCustomer.address && (
                        <Text size="xs" c="dimmed" mt={2}>
                          Address: {selectedCustomer.address}
                        </Text>
                      )}
                      {selectedCustomer.notes && (
                        <Text size="xs" mt={4}>
                          Notes: {selectedCustomer.notes}
                        </Text>
                      )}
                    </div>
                    <Group gap="xs" wrap="wrap">
                      <Button
                        size="xs"
                        variant="default"
                        leftSection={<IconEdit size={14} />}
                        onClick={() => openCustomerModal(selectedCustomer)}
                      >
                        Edit Customer
                      </Button>
                      <Button
                        size="xs"
                        variant="light"
                        leftSection={<IconBike size={14} />}
                        onClick={() => openVehicleModal(undefined, selectedCustomer.id)}
                      >
                        Add Vehicle
                      </Button>
                      <Button
                        size="xs"
                        leftSection={<IconPlus size={14} />}
                        onClick={() => openRecordModal(undefined, selectedCustomer.id)}
                      >
                        Add Record
                      </Button>
                      <ActionIcon
                        size="sm"
                        variant="subtle"
                        aria-label="Close customer panel"
                        onClick={() => setSelectedCustomer(null)}
                      >
                        <IconX size={16} />
                      </ActionIcon>
                    </Group>
                  </Group>

                  <Divider />

                  {/* Customer Vehicles */}
                  <div>
                    <Title order={5} mb="xs">
                      Vehicles ({selectedCustomer.vehicles.length})
                    </Title>
                    {selectedCustomer.vehicles.length === 0 ? (
                      <Text size="sm" c="dimmed">
                        No vehicles registered for this customer yet.
                      </Text>
                    ) : (
                      <Table.ScrollContainer minWidth={560}>
                        <Table striped highlightOnHover withTableBorder>
                          <Table.Thead>
                            <Table.Tr>
                              <Table.Th>Machine</Table.Th>
                              <Table.Th>Plate</Table.Th>
                              <Table.Th>Frame #</Table.Th>
                              <Table.Th>Year</Table.Th>
                              <Table.Th>Nickname</Table.Th>
                              <Table.Th w={110}>Actions</Table.Th>
                            </Table.Tr>
                          </Table.Thead>
                          <Table.Tbody>
                            {selectedCustomer.vehicles.map((v) => {
                              const m = machines.find((x) => x.id === v.machineId);
                              return (
                                <Table.Tr key={v.id}>
                                  <Table.Td fw={500}>{m ? `${m.brand} ${m.model}` : 'Unknown machine'}</Table.Td>
                                  <Table.Td>{v.licensePlate || '—'}</Table.Td>
                                  <Table.Td>{v.frameNumber || '—'}</Table.Td>
                                  <Table.Td>{v.year ?? '—'}</Table.Td>
                                  <Table.Td>{v.nickname || '—'}</Table.Td>
                                  <Table.Td>
                                    <Group gap={4} wrap="nowrap">
                                      <ActionIcon
                                        size="sm"
                                        variant="subtle"
                                        title="Add record for this vehicle"
                                        onClick={() => openRecordModal(undefined, selectedCustomer.id, v.id)}
                                      >
                                        <IconPlus size={14} />
                                      </ActionIcon>
                                      <ActionIcon
                                        size="sm"
                                        variant="subtle"
                                        title="Edit vehicle"
                                        onClick={() => openVehicleModal(v, selectedCustomer.id)}
                                      >
                                        <IconEdit size={14} />
                                      </ActionIcon>
                                      <ActionIcon
                                        size="sm"
                                        variant="subtle"
                                        color="red"
                                        title="Delete vehicle"
                                        onClick={() =>
                                          setDeleteTarget({
                                            kind: 'vehicle',
                                            id: v.id,
                                            label: vehicleDisplayLabel(v, machines),
                                          })
                                        }
                                      >
                                        <IconTrash size={14} />
                                      </ActionIcon>
                                    </Group>
                                  </Table.Td>
                                </Table.Tr>
                              );
                            })}
                          </Table.Tbody>
                        </Table>
                      </Table.ScrollContainer>
                    )}
                  </div>

                  {/* Customer Records */}
                  <div>
                    <Group justify="space-between" mb="xs">
                      <Title order={5}>Maintenance &amp; Purchase Records ({selectedCustomer.records.length})</Title>
                      <Text size="xs" c="dimmed">
                        Click any record to view or add parts &amp; warranties
                      </Text>
                    </Group>
                    {selectedCustomer.records.length === 0 ? (
                      <Text size="sm" c="dimmed">
                        No service or purchase records yet.
                      </Text>
                    ) : (
                      <Table.ScrollContainer minWidth={600}>
                        <Table striped highlightOnHover withTableBorder>
                          <Table.Thead>
                            <Table.Tr>
                              <Table.Th w={95}>Type</Table.Th>
                              <Table.Th w={115}>Date</Table.Th>
                              <Table.Th>Description</Table.Th>
                              <Table.Th>Invoice</Table.Th>
                              <Table.Th>Total</Table.Th>
                              <Table.Th w={80}>Items</Table.Th>
                              <Table.Th w={100}>Actions</Table.Th>
                            </Table.Tr>
                          </Table.Thead>
                          <Table.Tbody>
                            {selectedCustomer.records.map((r) => (
                              <Table.Tr
                                key={r.id}
                                style={{ cursor: 'pointer' }}
                                onClick={() => void openRecordDrawer(r.id)}
                              >
                                <Table.Td>
                                  <Badge variant="light" color={r.type === 'service' ? 'blue' : 'green'}>
                                    {r.type}
                                  </Badge>
                                </Table.Td>
                                <Table.Td>{formatDateShort(r.date)}</Table.Td>
                                <Table.Td fw={500}>{r.description}</Table.Td>
                                <Table.Td>{r.invoiceNumber || '—'}</Table.Td>
                                <Table.Td>{formatIdr(r.totalAmount)}</Table.Td>
                                <Table.Td>
                                  <Badge size="xs" variant="light" color="gray">
                                    {r.items.length}
                                  </Badge>
                                </Table.Td>
                                <Table.Td>
                                  <Group gap={4} wrap="nowrap">
                                    <ActionIcon
                                      size="sm"
                                      variant="subtle"
                                      title="Open items & warranties"
                                      onClick={(e) => {
                                        e.stopPropagation();
                                        void openRecordDrawer(r.id);
                                      }}
                                    >
                                      <IconEye size={14} />
                                    </ActionIcon>
                                    <ActionIcon
                                      size="sm"
                                      variant="subtle"
                                      title="Edit record"
                                      onClick={(e) => {
                                        e.stopPropagation();
                                        openRecordModal(r, selectedCustomer.id);
                                      }}
                                    >
                                      <IconEdit size={14} />
                                    </ActionIcon>
                                    <ActionIcon
                                      size="sm"
                                      variant="subtle"
                                      color="red"
                                      title="Delete record"
                                      onClick={(e) => {
                                        e.stopPropagation();
                                        setDeleteTarget({ kind: 'record', id: r.id, label: r.description });
                                      }}
                                    >
                                      <IconTrash size={14} />
                                    </ActionIcon>
                                  </Group>
                                </Table.Td>
                              </Table.Tr>
                            ))}
                          </Table.Tbody>
                        </Table>
                      </Table.ScrollContainer>
                    )}
                  </div>
                </Stack>
              </Card>
            )}
          </Stack>
        </Tabs.Panel>

        {/* --- VEHICLES TAB --- */}
        <Tabs.Panel value="vehicles" pt="md">
          <Stack gap="md">
            <Group wrap="wrap">
              <TextInput
                placeholder="Search vehicles by customer, plate, frame #, or nickname…"
                value={vehicleSearch}
                onChange={(e) => setVehicleSearch(e.currentTarget.value)}
                onKeyDown={(e) => {
                  if (e.key === 'Enter') void refreshVehicles();
                }}
                leftSection={<IconSearch size={16} />}
                style={{ flex: 1, minWidth: 240 }}
              />
              <Button variant="default" onClick={() => void refreshVehicles()}>
                Search
              </Button>
              <Button leftSection={<IconPlus size={16} />} onClick={() => openVehicleModal()}>
                Add Vehicle
              </Button>
            </Group>

            <Card withBorder p={0}>
              <Table.ScrollContainer minWidth={650}>
                <Table striped highlightOnHover>
                  <Table.Thead>
                    <Table.Tr>
                      <Table.Th>Vehicle</Table.Th>
                      <Table.Th>Owner</Table.Th>
                      <Table.Th>License Plate</Table.Th>
                      <Table.Th>Frame #</Table.Th>
                      <Table.Th w={75}>Year</Table.Th>
                      <Table.Th w={90}>Actions</Table.Th>
                    </Table.Tr>
                  </Table.Thead>
                  <Table.Tbody>
                    {allVehicles.length === 0 ? (
                      <Table.Tr>
                        <Table.Td colSpan={6}>
                          <EmptyState
                            icon={<IconBike size={24} />}
                            title="No vehicles found"
                            description="Register a customer's motorcycle to track its maintenance history."
                            action={
                              <Button size="xs" leftSection={<IconPlus size={14} />} onClick={() => openVehicleModal()}>
                                Add Vehicle
                              </Button>
                            }
                          />
                        </Table.Td>
                      </Table.Tr>
                    ) : (
                      allVehicles.map((v) => (
                        <Table.Tr key={v.id}>
                          <Table.Td>
                            <Text fw={500}>{v.nickname || `${v.machineBrand} ${v.machineModel}`}</Text>
                            {v.nickname && (
                              <Text size="xs" c="dimmed">
                                {v.machineBrand} {v.machineModel}
                              </Text>
                            )}
                          </Table.Td>
                          <Table.Td>{v.customerName}</Table.Td>
                          <Table.Td>{v.licensePlate || '—'}</Table.Td>
                          <Table.Td>{v.frameNumber || '—'}</Table.Td>
                          <Table.Td>{v.year ?? '—'}</Table.Td>
                          <Table.Td>
                            <Group gap={4} wrap="nowrap">
                              <ActionIcon size="sm" variant="subtle" onClick={() => openVehicleModal(v)}>
                                <IconEdit size={15} />
                              </ActionIcon>
                              <ActionIcon
                                size="sm"
                                variant="subtle"
                                color="red"
                                onClick={() =>
                                  setDeleteTarget({
                                    kind: 'vehicle',
                                    id: v.id,
                                    label: `${v.machineBrand} ${v.machineModel} (${v.customerName})`,
                                  })
                                }
                              >
                                <IconTrash size={15} />
                              </ActionIcon>
                            </Group>
                          </Table.Td>
                        </Table.Tr>
                      ))
                    )}
                  </Table.Tbody>
                </Table>
              </Table.ScrollContainer>
            </Card>
          </Stack>
        </Tabs.Panel>

        {/* --- RECORDS TAB --- */}
        <Tabs.Panel value="records" pt="md">
          <Stack gap="md">
            <Group wrap="wrap">
              <TextInput
                placeholder="Search records by customer, description, or invoice…"
                value={recordSearch}
                onChange={(e) => setRecordSearch(e.currentTarget.value)}
                leftSection={<IconSearch size={16} />}
                style={{ flex: 1, minWidth: 240 }}
              />
              <SegmentedControl
                value={recordTypeFilter}
                onChange={setRecordTypeFilter}
                data={[
                  { value: 'all', label: 'All' },
                  { value: 'service', label: 'Service' },
                  { value: 'purchase', label: 'Purchase' },
                ]}
              />
              <Button leftSection={<IconPlus size={16} />} onClick={() => openRecordModal()}>
                Add Record
              </Button>
            </Group>

            <Card withBorder p={0}>
              <Table.ScrollContainer minWidth={680}>
                <Table striped highlightOnHover>
                  <Table.Thead>
                    <Table.Tr>
                      <Table.Th>Customer</Table.Th>
                      <Table.Th w={95}>Type</Table.Th>
                      <Table.Th w={115}>Date</Table.Th>
                      <Table.Th>Description</Table.Th>
                      <Table.Th>Invoice</Table.Th>
                      <Table.Th>Total</Table.Th>
                      <Table.Th w={100}>Actions</Table.Th>
                    </Table.Tr>
                  </Table.Thead>
                  <Table.Tbody>
                    {filteredRecords.length === 0 ? (
                      <Table.Tr>
                        <Table.Td colSpan={7}>
                          <EmptyState
                            icon={<IconClipboardList size={24} />}
                            title="No records found"
                            description="Create a service or counter-purchase record, then add its parts and warranty details."
                            action={
                              <Button size="xs" leftSection={<IconPlus size={14} />} onClick={() => openRecordModal()}>
                                Add Record
                              </Button>
                            }
                          />
                        </Table.Td>
                      </Table.Tr>
                    ) : (
                      filteredRecords.map((r) => (
                        <Table.Tr
                          key={r.id}
                          style={{ cursor: 'pointer' }}
                          onClick={() => void openRecordDrawer(r.id)}
                        >
                          <Table.Td fw={500}>{r.customerName}</Table.Td>
                          <Table.Td>
                            <Badge variant="light" color={r.type === 'service' ? 'blue' : 'green'}>
                              {r.type}
                            </Badge>
                          </Table.Td>
                          <Table.Td>{formatDateShort(r.date)}</Table.Td>
                          <Table.Td>{r.description}</Table.Td>
                          <Table.Td>{r.invoiceNumber || '—'}</Table.Td>
                          <Table.Td>{formatIdr(r.totalAmount)}</Table.Td>
                          <Table.Td>
                            <Group gap={4} wrap="nowrap">
                              <ActionIcon
                                size="sm"
                                variant="subtle"
                                title="View items & warranties"
                                onClick={(e) => {
                                  e.stopPropagation();
                                  void openRecordDrawer(r.id);
                                }}
                              >
                                <IconEye size={15} />
                              </ActionIcon>
                              <ActionIcon
                                size="sm"
                                variant="subtle"
                                title="Edit record"
                                onClick={(e) => {
                                  e.stopPropagation();
                                  openRecordModal(r);
                                }}
                              >
                                <IconEdit size={15} />
                              </ActionIcon>
                              <ActionIcon
                                size="sm"
                                variant="subtle"
                                color="red"
                                title="Delete record"
                                onClick={(e) => {
                                  e.stopPropagation();
                                  setDeleteTarget({ kind: 'record', id: r.id, label: r.description });
                                }}
                              >
                                <IconTrash size={15} />
                              </ActionIcon>
                            </Group>
                          </Table.Td>
                        </Table.Tr>
                      ))
                    )}
                  </Table.Tbody>
                </Table>
              </Table.ScrollContainer>
            </Card>
          </Stack>
        </Tabs.Panel>

        {/* --- WARRANTIES & STATS TAB --- */}
        <Tabs.Panel value="insights" pt="md">
          <SimpleGrid cols={{ base: 1, lg: 2 }} spacing="md">
            <Card withBorder>
              <Stack gap="sm">
                <Group justify="space-between" align="center" wrap="wrap">
                  <Group gap="xs">
                    <ThemeIcon variant="light" color="orange" size="sm">
                      <IconShieldCheck size={14} />
                    </ThemeIcon>
                    <Title order={5}>Expiring Warranties</Title>
                  </Group>
                  <SegmentedControl
                    size="xs"
                    value={warrantyDays}
                    onChange={setWarrantyDays}
                    data={[
                      { value: '7', label: '7 days' },
                      { value: '30', label: '30 days' },
                      { value: '90', label: '90 days' },
                    ]}
                  />
                </Group>

                {insightsLoading ? (
                  <Text size="sm" c="dimmed">
                    Loading warranties…
                  </Text>
                ) : expiringWarranties.length === 0 ? (
                  <EmptyState
                    icon={<IconShieldCheck size={24} />}
                    title={`No warranties expiring within ${warrantyDays} days`}
                    description="Parts marked with warranty on maintenance records will appear here as their expiry date approaches."
                  />
                ) : (
                  <Table.ScrollContainer minWidth={440}>
                    <Table striped highlightOnHover withTableBorder>
                      <Table.Thead>
                        <Table.Tr>
                          <Table.Th>Customer</Table.Th>
                          <Table.Th>Item</Table.Th>
                          <Table.Th>Expires</Table.Th>
                        </Table.Tr>
                      </Table.Thead>
                      <Table.Tbody>
                        {expiringWarranties.map((w) => (
                          <Table.Tr
                            key={w.id}
                            style={{ cursor: 'pointer' }}
                            onClick={() => void openRecordDrawer(w.maintenanceRecordId)}
                          >
                            <Table.Td>
                              <Text size="sm" fw={500}>
                                {w.customerName ?? 'Customer'}
                              </Text>
                              {w.customerPhone && (
                                <Text size="xs" c="dimmed">
                                  {w.customerPhone}
                                </Text>
                              )}
                            </Table.Td>
                            <Table.Td>
                              <Text size="sm">
                                {formatCategory(w.category)}
                                {w.brand ? ` · ${w.brand}` : ''}
                              </Text>
                              {w.partNumber && (
                                <Text size="xs" c="dimmed" ff="monospace">
                                  {w.partNumber}
                                </Text>
                              )}
                            </Table.Td>
                            <Table.Td>
                              <Badge
                                size="sm"
                                variant="light"
                                color={w.daysUntilExpiry <= 7 ? 'orange' : 'blue'}
                              >
                                {w.daysUntilExpiry}d · {formatDateShort(w.expiryDate)}
                              </Badge>
                            </Table.Td>
                          </Table.Tr>
                        ))}
                      </Table.Tbody>
                    </Table>
                  </Table.ScrollContainer>
                )}
              </Stack>
            </Card>

            <Card withBorder>
              <Stack gap="sm">
                <Group gap="xs">
                  <ThemeIcon variant="light" color="blue" size="sm">
                    <IconChartBar size={14} />
                  </ThemeIcon>
                  <Title order={5}>Most Used Part Brands</Title>
                </Group>

                {insightsLoading ? (
                  <Text size="sm" c="dimmed">
                    Loading brand stats…
                  </Text>
                ) : brandStats.length === 0 ? (
                  <EmptyState
                    icon={<IconChartBar size={24} />}
                    title="No brand data yet"
                    description="As you record parts installed or sold with brand names (e.g. Honda, NSK, Shell), top brands appear here."
                  />
                ) : (
                  <Stack gap="xs">
                    {brandStats.map((b) => (
                      <div key={b.brand}>
                        <Group justify="space-between" mb={4}>
                          <Text size="sm" fw={500}>
                            {b.brand}
                          </Text>
                          <Text size="xs" c="dimmed">
                            {b.count} item{b.count === 1 ? '' : 's'}
                          </Text>
                        </Group>
                        <Progress value={(b.count / maxBrandCount) * 100} size="sm" radius="xl" />
                      </div>
                    ))}
                  </Stack>
                )}
              </Stack>
            </Card>
          </SimpleGrid>
        </Tabs.Panel>
      </Tabs>

      {/* --- RECORD DETAIL DRAWER (with Maintenance Items + Warranties!) --- */}
      <Drawer
        opened={!!drawerRecord}
        onClose={() => setDrawerRecord(null)}
        position="right"
        size="lg"
        title={
          drawerRecord ? (
            <Group gap="xs">
              <Badge variant="light" color={drawerRecord.type === 'service' ? 'blue' : 'green'}>
                {drawerRecord.type}
              </Badge>
              <Text fw={600}>{drawerRecord.description}</Text>
            </Group>
          ) : (
            'Record Details'
          )
        }
      >
        {drawerLoading || !drawerRecord ? (
          <Text size="sm" c="dimmed">
            Loading…
          </Text>
        ) : (
          <Stack gap="md">
            <Paper withBorder p="md">
              <Stack gap="xs">
                <Group justify="space-between">
                  <Text size="sm" c="dimmed">
                    Customer
                  </Text>
                  <Text size="sm" fw={600}>
                    {drawerRecord.customer?.name ?? 'Unknown'}
                  </Text>
                </Group>
                {drawerRecord.vehicle && (
                  <Group justify="space-between">
                    <Text size="sm" c="dimmed">
                      Vehicle
                    </Text>
                    <Text size="sm">{vehicleDisplayLabel(drawerRecord.vehicle, machines)}</Text>
                  </Group>
                )}
                <Group justify="space-between">
                  <Text size="sm" c="dimmed">
                    Date
                  </Text>
                  <Text size="sm">{formatDateShort(drawerRecord.date)}</Text>
                </Group>
                <Group justify="space-between">
                  <Text size="sm" c="dimmed">
                    Invoice
                  </Text>
                  <Text size="sm">{drawerRecord.invoiceNumber || '—'}</Text>
                </Group>
                <Group justify="space-between">
                  <Text size="sm" c="dimmed">
                    Total Amount
                  </Text>
                  <Text size="sm" fw={600}>
                    {formatIdr(drawerRecord.totalAmount)}
                  </Text>
                </Group>
                {drawerRecord.notes && (
                  <>
                    <Divider my={4} />
                    <Text size="xs" c="dimmed">
                      Notes: {drawerRecord.notes}
                    </Text>
                  </>
                )}
                <Group justify="flex-end" mt="xs">
                  <Button
                    size="xs"
                    variant="default"
                    leftSection={<IconEdit size={14} />}
                    onClick={() => openRecordModal(drawerRecord, drawerRecord.customerId)}
                  >
                    Edit Record
                  </Button>
                </Group>
              </Stack>
            </Paper>

            <Group justify="space-between" align="center">
              <Group gap="xs">
                <ThemeIcon variant="light" size="sm">
                  <IconPackage size={14} />
                </ThemeIcon>
                <Title order={5}>Parts &amp; Items ({drawerRecord.items.length})</Title>
              </Group>
              <Button size="xs" leftSection={<IconPlus size={14} />} onClick={() => openItemModal()}>
                Add Item
              </Button>
            </Group>

            {drawerRecord.items.length === 0 ? (
              <Paper withBorder p="md">
                <Text size="sm" c="dimmed" ta="center">
                  No items recorded yet. Click “Add Item” to log parts replaced/sold and track warranty expiry.
                </Text>
              </Paper>
            ) : (
              <Stack gap="xs">
                {drawerRecord.items.map((it) => {
                  const wBadge = it.hasWarranty ? warrantyBadgeInfo(it.warrantyExpiryDate) : null;
                  return (
                    <Paper key={it.id} withBorder p="sm">
                      <Group justify="space-between" align="flex-start" wrap="nowrap">
                        <Stack gap={3} style={{ flex: 1 }}>
                          <Group gap="xs" wrap="wrap">
                            <Text fw={600} size="sm">
                              {formatCategory(it.category)}
                              {it.brand ? ` · ${it.brand}` : ''}
                            </Text>
                            {wBadge && (
                              <Badge size="xs" color={wBadge.color} variant="light">
                                Warranty: {wBadge.label}
                              </Badge>
                            )}
                          </Group>
                          {it.partNumber && (
                            <Text size="xs" ff="monospace" c="dimmed">
                              Part #: {it.partNumber}
                            </Text>
                          )}
                          <Text size="xs" c="dimmed">
                            Qty: {it.quantity}
                            {it.unitPrice != null ? ` · Unit price: ${formatIdr(it.unitPrice)}` : ''}
                          </Text>
                          {it.hasWarranty && it.warrantyPeriodValue && (
                            <Text size="xs" c="teal">
                              Warranty: {it.warrantyPeriodValue} {it.warrantyPeriodUnit ?? 'months'}
                              {it.warrantyExpiryDate ? ` (expires ${formatDateShort(it.warrantyExpiryDate)})` : ''}
                              {it.warrantyNotes ? ` — ${it.warrantyNotes}` : ''}
                            </Text>
                          )}
                          {it.notes && (
                            <Text size="xs" c="dimmed">
                              {it.notes}
                            </Text>
                          )}
                        </Stack>
                        <Group gap={4} wrap="nowrap">
                          <ActionIcon size="sm" variant="subtle" onClick={() => openItemModal(it)}>
                            <IconEdit size={14} />
                          </ActionIcon>
                          <ActionIcon
                            size="sm"
                            variant="subtle"
                            color="red"
                            onClick={() =>
                              setDeleteTarget({
                                kind: 'item',
                                id: it.id,
                                label: `${formatCategory(it.category)}${it.partNumber ? ` (${it.partNumber})` : ''}`,
                              })
                            }
                          >
                            <IconTrash size={14} />
                          </ActionIcon>
                        </Group>
                      </Group>
                    </Paper>
                  );
                })}
              </Stack>
            )}
          </Stack>
        )}
      </Drawer>

      {/* --- CUSTOMER MODAL --- */}
      <Modal
        opened={customerModalOpen}
        onClose={() => setCustomerModalOpen(false)}
        title={customerForm.id ? 'Edit Customer' : 'Add New Customer'}
        size="md"
        centered
      >
        <Stack gap="sm">
          <TextInput
            label="Full Name"
            placeholder="e.g. Budi Santoso"
            required
            value={customerForm.name ?? ''}
            onChange={(e) => setCustomerForm({ ...customerForm, name: e.currentTarget.value })}
            data-autofocus
          />
          <Group grow>
            <TextInput
              label="Phone"
              placeholder="0812-xxxx-xxxx"
              value={customerForm.phone ?? ''}
              onChange={(e) => setCustomerForm({ ...customerForm, phone: e.currentTarget.value })}
            />
            <TextInput
              label="Alternate Phone"
              placeholder="Optional"
              value={customerForm.phoneAlt ?? ''}
              onChange={(e) => setCustomerForm({ ...customerForm, phoneAlt: e.currentTarget.value })}
            />
          </Group>
          <Group grow>
            <TextInput
              label="Email"
              placeholder="Optional"
              value={customerForm.email ?? ''}
              onChange={(e) => setCustomerForm({ ...customerForm, email: e.currentTarget.value })}
            />
            <TextInput
              label="Tag"
              placeholder="e.g. Regular, Fleet, VIP"
              value={customerForm.tag ?? ''}
              onChange={(e) => setCustomerForm({ ...customerForm, tag: e.currentTarget.value })}
            />
          </Group>
          <Textarea
            label="Address"
            placeholder="Optional"
            minRows={2}
            value={customerForm.address ?? ''}
            onChange={(e) => setCustomerForm({ ...customerForm, address: e.currentTarget.value })}
          />
          <Textarea
            label="Notes"
            placeholder="Any special preferences or reminders"
            minRows={2}
            value={customerForm.notes ?? ''}
            onChange={(e) => setCustomerForm({ ...customerForm, notes: e.currentTarget.value })}
          />
          <Group justify="flex-end" mt="xs">
            <Button variant="default" onClick={() => setCustomerModalOpen(false)} disabled={savingCustomer}>
              Cancel
            </Button>
            <Button onClick={() => void saveCustomer()} loading={savingCustomer} disabled={!customerForm.name?.trim()}>
              {customerForm.id ? 'Save Changes' : 'Create Customer'}
            </Button>
          </Group>
        </Stack>
      </Modal>

      {/* --- VEHICLE MODAL --- */}
      <Modal
        opened={vehicleModalOpen}
        onClose={() => setVehicleModalOpen(false)}
        title={editingVehicleId ? 'Edit Vehicle' : 'Add Vehicle'}
        size="md"
        centered
      >
        <Stack gap="sm">
          <Select
            label="Customer"
            required
            placeholder="Select customer…"
            searchable
            data={customers.map((c) => ({ value: c.id, label: c.phone ? `${c.name} (${c.phone})` : c.name }))}
            value={vehicleForm.customerId || null}
            onChange={(v) => setVehicleForm({ ...vehicleForm, customerId: v ?? '' })}
            disabled={!!editingVehicleId}
          />
          <Select
            label="Motorcycle / Machine"
            required
            placeholder="Search catalog machine…"
            searchable
            data={machines.map((m) => ({ value: m.id, label: formatMachineLabel(m) }))}
            value={vehicleForm.machineId || null}
            onChange={(v) => setVehicleForm({ ...vehicleForm, machineId: v ?? '', colorId: '' })}
            nothingFoundMessage="No machines found — create one in Browse"
          />
          <Group grow>
            <TextInput
              label="License Plate"
              placeholder="e.g. B 1234 XYZ"
              value={vehicleForm.licensePlate ?? ''}
              onChange={(e) => setVehicleForm({ ...vehicleForm, licensePlate: e.currentTarget.value })}
            />
            <NumberInput
              label="Year"
              placeholder="e.g. 2023"
              min={1970}
              max={2100}
              hideControls
              value={vehicleForm.year ?? ''}
              onChange={(v) => setVehicleForm({ ...vehicleForm, year: typeof v === 'number' ? v : null })}
            />
          </Group>
          <TextInput
            label="Frame / Serial Number"
            placeholder="Optional — helps filter exact catalog parts"
            value={vehicleForm.frameNumber ?? ''}
            onChange={(e) => setVehicleForm({ ...vehicleForm, frameNumber: e.currentTarget.value })}
          />
          {machineColors.length > 0 && (
            <Select
              label="Color (from catalog)"
              placeholder="Select color (optional)"
              clearable
              searchable
              data={machineColors.map((col) => ({ value: col.id, label: `${col.code} · ${col.name}` }))}
              value={vehicleForm.colorId || null}
              onChange={(v) => setVehicleForm({ ...vehicleForm, colorId: v ?? '' })}
            />
          )}
          <TextInput
            label="Nickname"
            placeholder="e.g. Black PCX, Delivery bike"
            value={vehicleForm.nickname ?? ''}
            onChange={(e) => setVehicleForm({ ...vehicleForm, nickname: e.currentTarget.value })}
          />
          <Textarea
            label="Notes"
            placeholder="Optional"
            minRows={2}
            value={vehicleForm.notes ?? ''}
            onChange={(e) => setVehicleForm({ ...vehicleForm, notes: e.currentTarget.value })}
          />
          <Group justify="flex-end" mt="xs">
            <Button variant="default" onClick={() => setVehicleModalOpen(false)} disabled={savingVehicle}>
              Cancel
            </Button>
            <Button
              onClick={() => void saveVehicle()}
              loading={savingVehicle}
              disabled={!vehicleForm.customerId || !vehicleForm.machineId}
            >
              {editingVehicleId ? 'Save Changes' : 'Add Vehicle'}
            </Button>
          </Group>
        </Stack>
      </Modal>

      {/* --- RECORD MODAL --- */}
      <Modal
        opened={recordModalOpen}
        onClose={() => setRecordModalOpen(false)}
        title={editingRecordId ? 'Edit Maintenance Record' : 'New Service / Purchase Record'}
        size="md"
        centered
      >
        <Stack gap="sm">
          <Select
            label="Customer"
            required
            placeholder="Search customer…"
            searchable
            data={customers.map((c) => ({ value: c.id, label: c.phone ? `${c.name} (${c.phone})` : c.name }))}
            value={recordForm.customerId || null}
            onChange={(v) =>
              setRecordForm({ ...recordForm, customerId: v ?? '', customerVehicleId: null })
            }
            disabled={!!editingRecordId}
          />
          <Select
            label="Vehicle (optional)"
            placeholder={
              recordForm.customerId
                ? recordVehicles.length
                  ? 'Select customer vehicle…'
                  : 'No vehicles registered for this customer'
                : 'Select a customer first'
            }
            clearable
            disabled={!recordForm.customerId || recordVehicles.length === 0}
            data={recordVehicles.map((v) => ({ value: v.id, label: vehicleDisplayLabel(v, machines) }))}
            value={recordForm.customerVehicleId}
            onChange={(v) => setRecordForm({ ...recordForm, customerVehicleId: v })}
          />
          <div>
            <Text size="sm" fw={500} mb={4}>
              Record Type
            </Text>
            <SegmentedControl
              fullWidth
              value={recordForm.type}
              onChange={(v) => setRecordForm({ ...recordForm, type: v as 'service' | 'purchase' })}
              data={[
                { value: 'service', label: 'Workshop Service' },
                { value: 'purchase', label: 'Parts Purchase' },
              ]}
            />
          </div>
          <TextInput
            label="Description"
            required
            placeholder="e.g. Routine oil change + front brake pads"
            value={recordForm.description}
            onChange={(e) => setRecordForm({ ...recordForm, description: e.currentTarget.value })}
          />
          <Group grow>
            <TextInput
              label="Date"
              type="date"
              value={toDateInputValue(recordForm.date)}
              onChange={(e) => setRecordForm({ ...recordForm, date: fromDateInputValue(e.currentTarget.value) })}
            />
            <TextInput
              label="Invoice Number (optional)"
              placeholder="e.g. INV-2026-001"
              value={recordForm.invoiceNumber}
              onChange={(e) => setRecordForm({ ...recordForm, invoiceNumber: e.currentTarget.value })}
            />
          </Group>
          <NumberInput
            label="Total Amount (IDR)"
            placeholder="e.g. 150000"
            prefix="Rp "
            thousandSeparator="."
            decimalSeparator=","
            min={0}
            hideControls
            value={recordForm.totalAmount}
            onChange={(v) => setRecordForm({ ...recordForm, totalAmount: v })}
          />
          <Textarea
            label="Notes"
            placeholder="Optional"
            minRows={2}
            value={recordForm.notes}
            onChange={(e) => setRecordForm({ ...recordForm, notes: e.currentTarget.value })}
          />
          <Group justify="flex-end" mt="xs">
            <Button variant="default" onClick={() => setRecordModalOpen(false)} disabled={savingRecord}>
              Cancel
            </Button>
            <Button
              onClick={() => void saveRecord()}
              loading={savingRecord}
              disabled={!recordForm.customerId || !recordForm.description.trim()}
            >
              {editingRecordId ? 'Save Changes' : 'Create & Open Record'}
            </Button>
          </Group>
        </Stack>
      </Modal>

      {/* --- MAINTENANCE ITEM MODAL --- */}
      <Modal
        opened={itemModalOpen}
        onClose={() => setItemModalOpen(false)}
        title={itemForm.id ? 'Edit Record Item' : 'Add Part / Item to Record'}
        size="md"
        centered
      >
        <Stack gap="sm">
          <Paper withBorder p="xs" bg="var(--mantine-color-default-hover)">
            <Stack gap="xs">
              <Text size="xs" fw={600}>
                Optional · Pick from catalog to auto-fill part number
              </Text>
              <Group gap="xs">
                <TextInput
                  size="xs"
                  placeholder="Search part number or name…"
                  value={partQuery}
                  onChange={(e) => setPartQuery(e.currentTarget.value)}
                  onKeyDown={(e) => {
                    if (e.key === 'Enter') void searchCatalogForItem();
                  }}
                  style={{ flex: 1 }}
                />
                <Button
                  size="xs"
                  variant="light"
                  onClick={() => void searchCatalogForItem()}
                  loading={partSearching}
                  disabled={!partQuery.trim()}
                >
                  Find
                </Button>
              </Group>
              {partResults.length > 0 && (
                <ScrollArea.Autosize mah={110}>
                  <Group gap={6}>
                    {partResults.map((r) => (
                      <Button
                        key={r.partId}
                        size="compact-xs"
                        variant="white"
                        color="dark"
                        onClick={() => {
                          setItemForm({
                            ...itemForm,
                            partId: r.partId,
                            partNumber: r.primaryNumber ?? itemForm.partNumber,
                            notes: itemForm.notes || r.name,
                          });
                          setPartResults([]);
                          setPartQuery('');
                        }}
                      >
                        {r.primaryNumber ? `${r.primaryNumber} · ` : ''}
                        {r.name}
                      </Button>
                    ))}
                  </Group>
                </ScrollArea.Autosize>
              )}
            </Stack>
          </Paper>

          <Select
            label="Category"
            required
            searchable
            data={MAINTENANCE_CATEGORIES}
            value={itemForm.category}
            onChange={(v) => setItemForm({ ...itemForm, category: (v as MaintenanceItemCategory) ?? 'other' })}
            allowDeselect={false}
          />
          <Group grow>
            <TextInput
              label="Part Number"
              placeholder="e.g. 6201 2RS or OEM code"
              value={itemForm.partNumber}
              onChange={(e) => setItemForm({ ...itemForm, partNumber: e.currentTarget.value })}
            />
            <TextInput
              label="Brand"
              placeholder="e.g. Honda, NSK, Shell"
              value={itemForm.brand}
              onChange={(e) => setItemForm({ ...itemForm, brand: e.currentTarget.value })}
            />
          </Group>
          <Group grow>
            <NumberInput
              label="Quantity"
              min={1}
              value={itemForm.quantity}
              onChange={(v) => setItemForm({ ...itemForm, quantity: typeof v === 'number' && v > 0 ? v : 1 })}
            />
            <NumberInput
              label="Unit Price (IDR)"
              placeholder="Optional"
              prefix="Rp "
              thousandSeparator="."
              decimalSeparator=","
              min={0}
              hideControls
              value={itemForm.unitPrice}
              onChange={(v) => setItemForm({ ...itemForm, unitPrice: v })}
            />
          </Group>

          <Divider my={4} label="Warranty" labelPosition="left" />
          <Switch
            label="This item includes a warranty"
            checked={itemForm.hasWarranty}
            onChange={(e) => setItemForm({ ...itemForm, hasWarranty: e.currentTarget.checked })}
          />
          {itemForm.hasWarranty && (
            <Stack gap="xs">
              <Group grow>
                <NumberInput
                  label="Duration"
                  min={1}
                  required
                  value={itemForm.warrantyPeriodValue}
                  onChange={(v) => setItemForm({ ...itemForm, warrantyPeriodValue: v })}
                />
                <Select
                  label="Unit"
                  data={[
                    { value: 'months', label: 'Months' },
                    { value: 'days', label: 'Days' },
                  ]}
                  value={itemForm.warrantyPeriodUnit}
                  onChange={(v) => setItemForm({ ...itemForm, warrantyPeriodUnit: (v as WarrantyPeriodUnit) ?? 'months' })}
                  allowDeselect={false}
                />
              </Group>
              <TextInput
                label="Warranty Start Date"
                type="date"
                value={toDateInputValue(itemForm.warrantyStartDate)}
                onChange={(e) =>
                  setItemForm({ ...itemForm, warrantyStartDate: fromDateInputValue(e.currentTarget.value) })
                }
              />
              {previewExpiryMs && (
                <Alert color="teal" variant="light" py={6}>
                  <Text size="xs">
                    Warranty expires on <strong>{formatDateShort(previewExpiryMs)}</strong>
                  </Text>
                </Alert>
              )}
              <TextInput
                label="Warranty Notes (optional)"
                placeholder="e.g. Covers manufacturing defects only"
                value={itemForm.warrantyNotes}
                onChange={(e) => setItemForm({ ...itemForm, warrantyNotes: e.currentTarget.value })}
              />
            </Stack>
          )}

          <Textarea
            label="Item Notes"
            placeholder="Optional"
            minRows={2}
            value={itemForm.notes}
            onChange={(e) => setItemForm({ ...itemForm, notes: e.currentTarget.value })}
          />

          <Group justify="flex-end" mt="xs">
            <Button variant="default" onClick={() => setItemModalOpen(false)} disabled={savingItem}>
              Cancel
            </Button>
            <Button onClick={() => void saveItem()} loading={savingItem}>
              {itemForm.id ? 'Save Item' : 'Add Item'}
            </Button>
          </Group>
        </Stack>
      </Modal>

      {/* --- DELETE CONFIRMATION MODAL --- */}
      <ConfirmModal
        opened={!!deleteTarget}
        onClose={() => !deleting && setDeleteTarget(null)}
        title={`Delete ${deleteTarget?.kind ?? 'item'}?`}
        confirmLabel="Delete"
        loading={deleting}
        onConfirm={() => void executeDelete()}
        message={
          deleteTarget ? (
            <>
              Are you sure you want to delete <strong>{deleteTarget.label}</strong>? This action cannot be undone from
              the app.
            </>
          ) : null
        }
      />
    </Stack>
  );
}
