import { useState, type ReactNode } from 'react';
import {
  Alert,
  Badge,
  Button,
  Group,
  Modal,
  Paper,
  Stack,
  Text,
  TextInput,
  ThemeIcon,
  Title,
} from '@mantine/core';
import {
  IconAlertTriangle,
  IconDeviceFloppy,
  IconMotorbike,
  IconPlus,
} from '@tabler/icons-react';
import { api } from '../api';
import { notifyError, notifySuccess } from '../notify';
import type { Machine, MaintenanceItemCategory, WarrantyPeriodUnit } from '../types';

export function formatMachineLabel(m: Pick<Machine, 'brand' | 'model' | 'yearFrom' | 'yearTo' | 'typeCode'>): string {
  const year =
    m.yearFrom && m.yearTo
      ? m.yearFrom === m.yearTo
        ? ` (${m.yearFrom})`
        : ` (${m.yearFrom}–${m.yearTo})`
      : m.yearFrom || m.yearTo
        ? ` (${m.yearFrom ?? m.yearTo})`
        : '';
  return `${m.brand} ${m.model}${year}`;
}

export function formatIdr(amount: number | null | undefined): string {
  if (amount == null || !Number.isFinite(amount)) return '—';
  return `Rp ${Math.round(amount).toLocaleString('id-ID')}`;
}

export const MAINTENANCE_CATEGORIES: { value: MaintenanceItemCategory; label: string }[] = [
  { value: 'bearing', label: 'Bearing' },
  { value: 'chain', label: 'Chain' },
  { value: 'sprocket', label: 'Sprocket' },
  { value: 'oil', label: 'Engine Oil' },
  { value: 'tire', label: 'Tire' },
  { value: 'brake_pad', label: 'Brake Pad' },
  { value: 'battery', label: 'Battery' },
  { value: 'spark_plug', label: 'Spark Plug' },
  { value: 'filter', label: 'Filter' },
  { value: 'seal', label: 'Seal' },
  { value: 'gasket', label: 'Gasket' },
  { value: 'engine_part', label: 'Engine Part' },
  { value: 'body_part', label: 'Body Part' },
  { value: 'electrical', label: 'Electrical' },
  { value: 'other', label: 'Other' },
];

export function formatCategory(cat: string): string {
  const found = MAINTENANCE_CATEGORIES.find((c) => c.value === cat);
  if (found) return found.label;
  return cat
    .replace(/_/g, ' ')
    .replace(/\b\w/g, (ch) => ch.toUpperCase());
}

export function toDateInputValue(ms: number | string | null | undefined): string {
  if (ms == null || ms === '') return '';
  const d = new Date(ms);
  if (Number.isNaN(d.getTime())) return '';
  return d.toISOString().slice(0, 10);
}

export function fromDateInputValue(val: string): number | null {
  if (!val || !val.trim()) return null;
  const d = new Date(`${val}T00:00:00`);
  return Number.isNaN(d.getTime()) ? null : d.getTime();
}

export function formatDateShort(ms: number | string | null | undefined): string {
  if (ms == null || ms === '') return '—';
  const d = new Date(ms);
  if (Number.isNaN(d.getTime())) return '—';
  return d.toLocaleDateString('en-GB', { day: '2-digit', month: 'short', year: 'numeric' });
}

export function calculateWarrantyExpiry(
  startMs: number | null | undefined,
  value: number | null | undefined,
  unit: WarrantyPeriodUnit | null | undefined,
): number | null {
  if (!startMs || !value || value <= 0 || !unit) return null;
  const d = new Date(startMs);
  if (Number.isNaN(d.getTime())) return null;
  if (unit === 'days') {
    d.setDate(d.getDate() + value);
  } else {
    d.setMonth(d.getMonth() + value);
  }
  return d.getTime();
}

export function warrantyBadgeInfo(expiryMs: number | null | undefined): {
  label: string;
  color: string;
} | null {
  if (!expiryMs) return null;
  const now = Date.now();
  const daysLeft = Math.ceil((expiryMs - now) / (24 * 60 * 60 * 1000));
  if (daysLeft <= 0) return { label: 'Expired', color: 'red' };
  if (daysLeft <= 7) return { label: `${daysLeft}d left`, color: 'orange' };
  if (daysLeft <= 30) return { label: `${daysLeft}d left`, color: 'blue' };
  return { label: `Active (${daysLeft}d)`, color: 'green' };
}

export function PageHeader({
  title,
  description,
  actions,
}: {
  title: string;
  description: string;
  actions?: ReactNode;
}) {
  return (
    <Group justify="space-between" align="flex-start" wrap="wrap" gap="sm">
      <div>
        <Title order={3}>{title}</Title>
        <Text size="sm" c="dimmed">
          {description}
        </Text>
      </div>
      {actions && <Group gap="xs">{actions}</Group>}
    </Group>
  );
}

export function ActiveMachineBanner({
  machine,
  purpose,
  onCreateMachine,
}: {
  machine?: Machine;
  purpose: string;
  onCreateMachine?: () => void;
}) {
  if (!machine) {
    return (
      <Alert
        color="orange"
        variant="light"
        icon={<IconAlertTriangle size={18} />}
        title="No machine selected"
      >
        <Group justify="space-between" align="center" wrap="wrap" gap="sm">
          <Text size="sm">
            Pick a machine from the selector in the top bar before continuing, or create a new machine first.
          </Text>
          {onCreateMachine && (
            <Button size="xs" leftSection={<IconPlus size={14} />} onClick={onCreateMachine}>
              Create machine
            </Button>
          )}
        </Group>
      </Alert>
    );
  }

  return (
    <Paper withBorder px="md" py="xs" bg="var(--mantine-primary-color-light)">
      <Group justify="space-between" align="center" wrap="wrap" gap="xs">
        <Group gap="xs">
          <ThemeIcon size="sm" variant="filled">
            <IconMotorbike size={14} />
          </ThemeIcon>
          <Text size="sm">
            <strong>{purpose}:</strong> {formatMachineLabel(machine)}
          </Text>
          {machine.typeCode && (
            <Badge size="xs" variant="white" color="dark">
              {machine.typeCode}
            </Badge>
          )}
          {machine.kCode && (
            <Badge size="xs" variant="light">
              {machine.kCode}
            </Badge>
          )}
        </Group>
        <Text size="xs" c="dimmed">
          Change machine anytime from the top-right selector
        </Text>
      </Group>
    </Paper>
  );
}

export function EmptyState({
  icon,
  title,
  description,
  action,
}: {
  icon: ReactNode;
  title: string;
  description: string;
  action?: ReactNode;
}) {
  return (
    <Stack align="center" gap="xs" py="xl" px="md">
      <ThemeIcon variant="light" size={48} radius="xl">
        {icon}
      </ThemeIcon>
      <Text fw={600} ta="center">
        {title}
      </Text>
      <Text size="sm" c="dimmed" ta="center" maw={460}>
        {description}
      </Text>
      {action && <div style={{ marginTop: 4 }}>{action}</div>}
    </Stack>
  );
}

export function ConfirmModal({
  opened,
  onClose,
  title,
  message,
  confirmLabel = 'Confirm',
  confirmColor = 'red',
  loading = false,
  onConfirm,
}: {
  opened: boolean;
  onClose: () => void;
  title: string;
  message: ReactNode;
  confirmLabel?: string;
  confirmColor?: string;
  loading?: boolean;
  onConfirm: () => void;
}) {
  return (
    <Modal opened={opened} onClose={onClose} title={title} size="sm" centered>
      <Stack gap="md">
        <Text size="sm">{message}</Text>
        <Group justify="flex-end" gap="xs">
          <Button variant="default" onClick={onClose} disabled={loading}>
            Cancel
          </Button>
          <Button color={confirmColor} onClick={onConfirm} loading={loading}>
            {confirmLabel}
          </Button>
        </Group>
      </Stack>
    </Modal>
  );
}

export function CreatePartModal({
  opened,
  onClose,
  onCreated,
  defaultNumber = '',
  title = 'Create New Part',
  submitLabel = 'Create Part',
}: {
  opened: boolean;
  onClose: () => void;
  onCreated: (partId: string, partNumber: string) => void;
  defaultNumber?: string;
  title?: string;
  submitLabel?: string;
}) {
  const [partNumber, setPartNumber] = useState(defaultNumber);
  const [nameNormalized, setNameNormalized] = useState('');
  const [nameRaw, setNameRaw] = useState('');
  const [brand, setBrand] = useState('');
  const [category, setCategory] = useState('');
  const [saving, setSaving] = useState(false);
  const [err, setErr] = useState('');

  async function handleSave() {
    const num = partNumber.trim();
    const raw = (nameRaw.trim() || nameNormalized.trim());
    if (!num || !raw) {
      setErr('Part number and part name are required.');
      return;
    }
    setSaving(true);
    setErr('');
    try {
      const res = await api.createPart({
        partNumber: num,
        nameRaw: raw,
        nameNormalized: nameNormalized.trim() || undefined,
        brand: brand.trim() || undefined,
        category: category.trim() || undefined,
      });
      notifySuccess('Part created', `${num} · ${nameNormalized.trim() || raw}`);
      setPartNumber('');
      setNameNormalized('');
      setNameRaw('');
      setBrand('');
      setCategory('');
      onClose();
      onCreated(res.partId, num);
    } catch (e) {
      const msg = e instanceof Error ? e.message : String(e);
      setErr(msg);
      notifyError('Could not create part', msg);
    } finally {
      setSaving(false);
    }
  }

  return (
    <Modal opened={opened} onClose={onClose} title={title} size="md" centered>
      <Stack gap="sm">
        <Text size="xs" c="dimmed">
          Creates a canonical part with a primary part number. Use this for aftermarket/standard parts (e.g. bearing
          6201 2RS) or parts not yet ingested from a catalog PDF.
        </Text>
        <TextInput
          label="Part Number"
          placeholder="e.g. 12200-KVY-900 or 6201 2RS"
          value={partNumber}
          onChange={(e) => setPartNumber(e.currentTarget.value)}
          required
          data-autofocus
        />
        <TextInput
          label="Part Name"
          description="Clear display name shown to clerks (e.g. Bearing 6201 2RS)"
          placeholder="e.g. Cylinder Head Gasket or Bearing 6201 2RS"
          value={nameNormalized}
          onChange={(e) => setNameNormalized(e.currentTarget.value)}
          required
        />
        <TextInput
          label="Catalog Raw Name (optional)"
          description="Leave empty to use the Part Name above"
          placeholder="e.g. GASKET, CYLINDER HEAD"
          value={nameRaw}
          onChange={(e) => setNameRaw(e.currentTarget.value)}
        />
        <Group grow>
          <TextInput
            label="Brand (optional)"
            placeholder="e.g. Honda, NSK, NTN"
            value={brand}
            onChange={(e) => setBrand(e.currentTarget.value)}
          />
          <TextInput
            label="Category (optional)"
            placeholder="e.g. Bearing, Gasket"
            value={category}
            onChange={(e) => setCategory(e.currentTarget.value)}
          />
        </Group>
        {err && (
          <Alert color="red" variant="light">
            {err}
          </Alert>
        )}
        <Group justify="flex-end" mt="xs">
          <Button variant="default" onClick={onClose} disabled={saving}>
            Cancel
          </Button>
          <Button
            leftSection={<IconDeviceFloppy size={16} />}
            onClick={handleSave}
            loading={saving}
            disabled={!partNumber.trim() || (!nameNormalized.trim() && !nameRaw.trim())}
          >
            {submitLabel}
          </Button>
        </Group>
      </Stack>
    </Modal>
  );
}
