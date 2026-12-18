import { useEffect, useMemo, useState } from 'react';
import {
  Alert,
  Badge,
  Button,
  Card,
  Divider,
  Group,
  Modal,
  NumberInput,
  Paper,
  Select,
  SimpleGrid,
  Skeleton,
  Stack,
  Table,
  Text,
  Textarea,
  TextInput,
  ThemeIcon,
  Title,
} from '@mantine/core';
import { useDisclosure } from '@mantine/hooks';
import {
  IconAlertTriangle,
  IconArrowsExchange,
  IconBarcode,
  IconClock,
  IconDeviceFloppy,
  IconMapPin,
  IconPencil,
  IconPhotoScan,
  IconPlus,
  IconSearch,
  IconStack2,
  IconStarFilled,
  IconTrash,
  IconUpload,
  IconX,
} from '@tabler/icons-react';
import { api, imageUrl } from './api';
import {
  ConfirmModal,
  CreatePartModal,
  EmptyState,
  PageHeader,
  formatMachineLabel,
} from './components/UiHelpers';
import type { ImportMode } from './ImportHub';
import { notifyError, notifySuccess } from './notify';
import type {
  Assembly,
  FullAssembly,
  Machine,
  MachineVariant,
  PartFull,
  Resolution,
  SearchResult,
} from './types';

function serialText(from: string | null, to: string | null): string {
  if (from && to) return ` · s/n ${from}–${to}`;
  if (from) return ` · s/n ≥${from}`;
  if (to) return ` · s/n ≤${to}`;
  return '';
}

function ApplicabilityBadge({
  number,
  variantName,
  qty,
  serialFrom,
  serialTo,
}: {
  number: string | null;
  variantName: string | null;
  qty: number;
  serialFrom: string | null;
  serialTo: string | null;
}) {
  return (
    <Badge variant="light" color={variantName ? 'teal' : 'gray'}>
      {number ?? '?'}
      {variantName ? ` · ${variantName}` : ''} ×{qty}
      {serialText(serialFrom, serialTo)}
    </Badge>
  );
}

function StatTile({ label, value }: { label: string; value: number }) {
  return (
    <Paper withBorder p="sm">
      <Text size="xs" c="dimmed">
        {label}
      </Text>
      <Text fw={700} fz="xl">
        {value}
      </Text>
    </Paper>
  );
}

function MachineModal({
  opened,
  onClose,
  machine,
  variants,
  onSaved,
  onDeleted,
  onVariantAdded,
}: {
  opened: boolean;
  onClose: () => void;
  machine: Machine | null; // null = create mode
  variants: MachineVariant[];
  onSaved: () => void;
  onDeleted?: () => void;
  onVariantAdded?: () => void;
}) {
  const isEdit = !!machine;
  const [brand, setBrand] = useState('Honda');
  const [model, setModel] = useState('');
  const [typeCode, setTypeCode] = useState('');
  const [kCode, setKCode] = useState('');
  const [yearFrom, setYearFrom] = useState<number | string>('');
  const [yearTo, setYearTo] = useState<number | string>('');
  const [notes, setNotes] = useState('');
  const [newVariant, setNewVariant] = useState('');
  const [addingVariant, setAddingVariant] = useState(false);
  const [saving, setSaving] = useState(false);
  const [deleting, setDeleting] = useState(false);
  const [confirmDelete, setConfirmDelete] = useState(false);
  const [err, setErr] = useState('');

  useEffect(() => {
    if (!opened) return;
    setErr('');
    setNewVariant('');
    if (machine) {
      setBrand(machine.brand);
      setModel(machine.model);
      setTypeCode(machine.typeCode ?? '');
      setKCode(machine.kCode ?? '');
      setYearFrom(machine.yearFrom ?? '');
      setYearTo(machine.yearTo ?? '');
      setNotes(machine.notes ?? '');
    } else {
      setBrand('Honda');
      setModel('');
      setTypeCode('');
      setKCode('');
      setYearFrom('');
      setYearTo('');
      setNotes('');
    }
  }, [opened, machine]);

  async function handleSave() {
    if (!brand.trim() || !model.trim()) {
      setErr('Brand and model are required.');
      return;
    }
    setSaving(true);
    setErr('');
    const payload = {
      brand: brand.trim(),
      model: model.trim(),
      typeCode: typeCode.trim() || null,
      kCode: kCode.trim() || null,
      yearFrom: typeof yearFrom === 'number' ? yearFrom : null,
      yearTo: typeof yearTo === 'number' ? yearTo : null,
      notes: notes.trim() || null,
    };
    try {
      if (machine) {
        await api.updateMachine(machine.id, payload);
        notifySuccess(`Updated ${payload.brand} ${payload.model}`);
      } else {
        await api.createMachine(payload);
        notifySuccess(`Created ${payload.brand} ${payload.model}`);
      }
      onClose();
      onSaved();
    } catch (e) {
      setErr(e instanceof Error ? e.message : String(e));
    } finally {
      setSaving(false);
    }
  }

  async function handleAddVariant() {
    if (!machine || !newVariant.trim()) return;
    setAddingVariant(true);
    try {
      await api.createVariant(machine.id, newVariant.trim());
      notifySuccess(`Variant "${newVariant.trim()}" added`);
      setNewVariant('');
      onVariantAdded?.();
    } catch (e) {
      notifyError('Could not add variant', e instanceof Error ? e.message : String(e));
    } finally {
      setAddingVariant(false);
    }
  }

  async function handleDelete() {
    if (!machine) return;
    setDeleting(true);
    try {
      await api.deleteMachine(machine.id);
      notifySuccess(`Deleted ${machine.brand} ${machine.model}`);
      setConfirmDelete(false);
      onClose();
      onDeleted?.();
    } catch (e) {
      setErr(e instanceof Error ? e.message : String(e));
    } finally {
      setDeleting(false);
    }
  }

  return (
    <>
      <Modal
        opened={opened}
        onClose={onClose}
        title={isEdit ? `Edit Machine — ${machine.brand} ${machine.model}` : 'Create New Machine'}
        size="md"
        centered
      >
        <Stack gap="sm">
          <Group grow>
            <TextInput
              label="Brand"
              placeholder="e.g. Honda, Yamaha"
              value={brand}
              onChange={(e) => setBrand(e.currentTarget.value)}
              required
            />
            <TextInput
              label="Model"
              placeholder="e.g. PCX 160, BeAT eSP"
              value={model}
              onChange={(e) => setModel(e.currentTarget.value)}
              required
              data-autofocus
            />
          </Group>
          <Group grow>
            <TextInput
              label="Type Code (optional)"
              placeholder="e.g. WW160A"
              value={typeCode}
              onChange={(e) => setTypeCode(e.currentTarget.value)}
            />
            <TextInput
              label="K-Code (optional)"
              placeholder="e.g. K1Z, K81"
              value={kCode}
              onChange={(e) => setKCode(e.currentTarget.value)}
            />
          </Group>
          <Group grow>
            <NumberInput
              label="Year From (optional)"
              placeholder="e.g. 2021"
              min={1970}
              max={2100}
              value={yearFrom}
              onChange={setYearFrom}
              hideControls
            />
            <NumberInput
              label="Year To (optional)"
              placeholder="e.g. 2024"
              min={1970}
              max={2100}
              value={yearTo}
              onChange={setYearTo}
              hideControls
            />
          </Group>
          <Textarea
            label="Notes (optional)"
            placeholder="Catalog edition, special remarks…"
            minRows={2}
            value={notes}
            onChange={(e) => setNotes(e.currentTarget.value)}
          />

          {isEdit && (
            <>
              <Divider my={4} label="Machine Variants" labelPosition="left" />
              <Group gap={6}>
                {variants.length === 0 ? (
                  <Text size="xs" c="dimmed">
                    No variants yet (e.g. CBS, ABS, STD). Usually created automatically during ingest.
                  </Text>
                ) : (
                  variants.map((v) => (
                    <Badge key={v.id} variant="light" color="teal">
                      {v.name}
                    </Badge>
                  ))
                )}
              </Group>
              <Group gap="xs">
                <TextInput
                  size="xs"
                  placeholder="Add variant (e.g. ABS)"
                  value={newVariant}
                  onChange={(e) => setNewVariant(e.currentTarget.value)}
                  onKeyDown={(e) => {
                    if (e.key === 'Enter') void handleAddVariant();
                  }}
                  style={{ flex: 1 }}
                />
                <Button
                  size="xs"
                  variant="light"
                  onClick={() => void handleAddVariant()}
                  loading={addingVariant}
                  disabled={!newVariant.trim()}
                >
                  Add variant
                </Button>
              </Group>
            </>
          )}

          {err && (
            <Alert color="red" variant="light">
              {err}
            </Alert>
          )}

          <Group justify="space-between" mt="sm">
            {isEdit ? (
              <Button
                variant="light"
                color="red"
                leftSection={<IconTrash size={15} />}
                onClick={() => setConfirmDelete(true)}
              >
                Delete machine
              </Button>
            ) : (
              <span />
            )}
            <Group gap="xs">
              <Button variant="default" onClick={onClose} disabled={saving}>
                Cancel
              </Button>
              <Button
                leftSection={<IconDeviceFloppy size={16} />}
                onClick={() => void handleSave()}
                loading={saving}
                disabled={!brand.trim() || !model.trim()}
              >
                {isEdit ? 'Save changes' : 'Create machine'}
              </Button>
            </Group>
          </Group>
        </Stack>
      </Modal>

      <ConfirmModal
        opened={confirmDelete}
        onClose={() => !deleting && setConfirmDelete(false)}
        title="Delete machine?"
        confirmLabel="Delete machine"
        loading={deleting}
        onConfirm={() => void handleDelete()}
        message={
          machine ? (
            <>
              Delete <strong>{machine.brand} {machine.model}</strong>? This removes all of its diagrams, positions,
              variants, and colors from every clerk device on the next sync. Canonical parts shared across machines are
              kept.
            </>
          ) : null
        }
      />
    </>
  );
}

export function BrowseView({
  machineId,
  machine,
  refreshKey,
  onMachinesChanged,
  onGoToImport,
  onEditDots,
  onManageSubstitutes,
}: {
  machineId: string;
  machine?: Machine;
  refreshKey: number;
  onMachinesChanged: () => void;
  onGoToImport?: (mode?: ImportMode) => void;
  onEditDots?: (assemblyId: string) => void;
  onManageSubstitutes?: (partId: string) => void;
}) {
  const [machineModalOpen, setMachineModalOpen] = useState(false);
  const [editingMachine, setEditingMachine] = useState<Machine | null>(null);
  const [createPartOpen, { open: openCreatePart, close: closeCreatePart }] = useDisclosure(false);

  const [assemblies, setAssemblies] = useState<Assembly[]>([]);
  const [variants, setVariants] = useState<MachineVariant[]>([]);
  const [variantId, setVariantId] = useState<string | null>(null);
  const [serial, setSerial] = useState('');
  const [asmId, setAsmId] = useState<string | null>(null);
  const [full, setFull] = useState<FullAssembly | null>(null);
  const [selectedItemId, setSelectedItemId] = useState<string | null>(null);
  const [loadingFull, setLoadingFull] = useState(false);
  const [browseErr, setBrowseErr] = useState('');

  // Global part lookup
  const [lookupNo, setLookupNo] = useState('');
  const [candidates, setCandidates] = useState<SearchResult[]>([]);
  const [part, setPart] = useState<PartFull | null>(null);
  const [lookupState, setLookupState] = useState<'idle' | 'loading' | 'notfound' | 'error'>('idle');
  const [lookupErr, setLookupErr] = useState('');

  const loadMachineData = (id: string) => {
    api.listAssemblies(id).then(setAssemblies).catch((e) => setBrowseErr(String(e)));
    api.listVariants(id).then(setVariants).catch((e) => setBrowseErr(String(e)));
  };

  useEffect(() => {
    setAsmId(null);
    setFull(null);
    setSelectedItemId(null);
    setVariantId(null);
    setSerial('');
    setBrowseErr('');
    if (!machineId) {
      setAssemblies([]);
      setVariants([]);
      return;
    }
    loadMachineData(machineId);
  }, [machineId, refreshKey]);

  async function openAssembly(id: string | null, filter?: { variantId?: string; serial?: string }) {
    setAsmId(id);
    setFull(null);
    setSelectedItemId(null);
    setBrowseErr('');
    if (!id) return;
    setLoadingFull(true);
    try {
      setFull(await api.getAssemblyFull(id, filter));
    } catch (e) {
      setBrowseErr(e instanceof Error ? e.message : String(e));
    } finally {
      setLoadingFull(false);
    }
  }

  function applyFilter(nextVariantId: string | null, nextSerial: string) {
    setVariantId(nextVariantId);
    setSerial(nextSerial);
    if (asmId) {
      void openAssembly(asmId, {
        variantId: nextVariantId ?? undefined,
        serial: nextSerial.trim() || undefined,
      });
    }
  }

  async function lookup() {
    if (!lookupNo.trim()) return;
    setPart(null);
    setCandidates([]);
    setLookupErr('');
    setLookupState('loading');
    try {
      const { results } = await api.searchParts(lookupNo.trim());
      if (results.length === 0) {
        setLookupState('notfound');
        return;
      }
      setCandidates(results);
      setLookupState('idle');
      if (results.length === 1) await openPart(results[0].partId);
    } catch (e) {
      setLookupErr(e instanceof Error ? e.message : String(e));
      setLookupState('error');
    }
  }

  async function openPart(id: string) {
    try {
      setPart(await api.getPart(id));
    } catch (e) {
      setLookupErr(e instanceof Error ? e.message : String(e));
      setLookupState('error');
    }
  }

  const groupedAssemblies = useMemo(() => {
    const engine = assemblies
      .filter((a) => a.groupType === 'engine')
      .map((a) => ({ value: a.id, label: `${a.code} · ${a.name}${a.imageRef ? '' : ' (no image)'}` }));
    const frame = assemblies
      .filter((a) => a.groupType === 'frame')
      .map((a) => ({ value: a.id, label: `${a.code} · ${a.name}${a.imageRef ? '' : ' (no image)'}` }));
    const groups = [];
    if (engine.length) groups.push({ group: `Engine (${engine.length})`, items: engine });
    if (frame.length) groups.push({ group: `Frame (${frame.length})`, items: frame });
    return groups;
  }, [assemblies]);

  const nEngine = assemblies.filter((a) => a.groupType === 'engine').length;
  const nFrame = assemblies.filter((a) => a.groupType === 'frame').length;
  const unmappedCount = full ? full.items.filter((it) => it.dots.length === 0).length : 0;
  const filterActive = !!variantId || !!serial.trim();

  // Mirror mobile's substitute semantics: only call siblings "Obsolete" when a NUMBERED replacement is current.
  const hasNumberedReplacement = part
    ? (part.isCurrentReplacement && part.numbers.length > 0) ||
      part.substitutes.some((s) => s.isCurrent && !!s.primaryNumber)
    : false;

  return (
    <Stack gap="md">
      <PageHeader
        title="Browse & Search Catalog"
        description="Inspect machines, exploded diagrams, fitment rules, and search parts across the entire shop catalog."
        actions={
          <>
            <Button
              variant="default"
              leftSection={<IconPlus size={16} />}
              onClick={() => {
                setEditingMachine(null);
                setMachineModalOpen(true);
              }}
            >
              New Machine
            </Button>
            <Button variant="default" leftSection={<IconBarcode size={16} />} onClick={openCreatePart}>
              New Part
            </Button>
            {onGoToImport && (
              <Button leftSection={<IconUpload size={16} />} onClick={() => onGoToImport('single')}>
                Import Pages
              </Button>
            )}
          </>
        }
      />

      {/* Global Part Search — prominent since shop owners search parts all day */}
      <Card withBorder>
        <Stack gap="sm">
          <Group justify="space-between" align="center">
            <Group gap="xs">
              <ThemeIcon variant="light" size="sm">
                <IconBarcode size={14} />
              </ThemeIcon>
              <Title order={5}>Quick Part Lookup (All Machines)</Title>
            </Group>
            <Text size="xs" c="dimmed">
              Dashes are optional — search any OEM, alternate number, name, or Indonesian alias
            </Text>
          </Group>

          <Group align="flex-end" wrap="wrap">
            <TextInput
              placeholder="e.g. 12251KVY, 31928-MFF-D01, or “paking”"
              value={lookupNo}
              onChange={(e) => setLookupNo(e.currentTarget.value)}
              onKeyDown={(e) => {
                if (e.key === 'Enter') void lookup();
              }}
              style={{ flex: 1, minWidth: 260 }}
              leftSection={<IconSearch size={16} />}
              rightSection={
                lookupNo ? (
                  <Button
                    size="compact-xs"
                    variant="subtle"
                    color="gray"
                    px={4}
                    onClick={() => {
                      setLookupNo('');
                      setCandidates([]);
                      setPart(null);
                      setLookupState('idle');
                    }}
                  >
                    <IconX size={14} />
                  </Button>
                ) : null
              }
            />
            <Button
              leftSection={<IconSearch size={16} />}
              onClick={() => void lookup()}
              disabled={!lookupNo.trim()}
              loading={lookupState === 'loading'}
            >
              Search
            </Button>
          </Group>

          {lookupState === 'notfound' && (
            <Alert color="gray" variant="light">
              <Group justify="space-between" align="center" wrap="wrap" gap="xs">
                <Text size="sm">
                  No matches for <strong>“{lookupNo.trim()}”</strong>. Try fewer characters, or create this part
                  manually.
                </Text>
                <Button size="xs" variant="light" leftSection={<IconPlus size={14} />} onClick={openCreatePart}>
                  Create New Part
                </Button>
              </Group>
            </Alert>
          )}

          {candidates.length > 1 && (
            <Stack gap={6}>
              <Text size="xs" c="dimmed" fw={600}>
                {candidates.length} matches — select one to inspect:
              </Text>
              <Group gap={6}>
                {candidates.map((r) => (
                  <Button
                    key={r.partId}
                    size="compact-xs"
                    variant={part?.id === r.partId ? 'filled' : 'light'}
                    onClick={() => void openPart(r.partId)}
                  >
                    {r.primaryNumber ? `${r.primaryNumber} · ` : ''}
                    {r.name}
                  </Button>
                ))}
              </Group>
            </Stack>
          )}

          {lookupState === 'error' && (
            <Alert color="red" variant="light">
              {lookupErr}
            </Alert>
          )}

          {part && (
            <Paper withBorder p="md" bg="var(--mantine-color-body)">
              <Stack gap="sm">
                <Group justify="space-between" align="flex-start" wrap="wrap">
                  <div>
                    <Group gap="xs">
                      <Title order={5}>{part.nameNormalized ?? part.nameRaw}</Title>
                      {part.category && (
                        <Badge size="xs" variant="outline" color="gray">
                          {part.category}
                        </Badge>
                      )}
                      {part.isCurrentReplacement && (
                        <Badge color="yellow" variant="filled" leftSection={<IconStarFilled size={11} />}>
                          {part.numbers.length > 0 ? 'Current replacement' : 'Preferred substitute'}
                        </Badge>
                      )}
                    </Group>
                    {part.nameNormalized && part.nameNormalized !== part.nameRaw && (
                      <Text size="xs" c="dimmed">
                        Catalog raw name: {part.nameRaw}
                      </Text>
                    )}
                    {part.notes && (
                      <Text size="sm" mt={4}>
                        {part.notes}
                      </Text>
                    )}
                  </div>

                  {onManageSubstitutes && (
                    <Button
                      size="xs"
                      variant="light"
                      leftSection={<IconArrowsExchange size={14} />}
                      onClick={() => onManageSubstitutes(part.id)}
                    >
                      Manage substitutes
                    </Button>
                  )}
                </Group>

                <div>
                  <Text size="xs" c="dimmed" fw={600} mb={4}>
                    Part numbers
                  </Text>
                  <Group gap="xs">
                    {part.numbers.length === 0 ? (
                      <Text size="xs" c="dimmed">
                        No part numbers recorded.
                      </Text>
                    ) : (
                      part.numbers.map((n) => (
                        <Badge
                          key={n.value}
                          variant={n.isPrimary ? 'filled' : 'light'}
                          color={n.kind === 'oem' ? 'wemo' : 'gray'}
                        >
                          {n.value} · {n.kind}
                          {n.brand ? ` · ${n.brand}` : ''}
                        </Badge>
                      ))
                    )}
                  </Group>
                </div>

                {part.aliases && part.aliases.length > 0 && (
                  <div>
                    <Text size="xs" c="dimmed" fw={600} mb={4}>
                      Local aliases
                    </Text>
                    <Group gap={6}>
                      {part.aliases.map((al) => (
                        <Badge key={al.id} variant="dot" color="blue">
                          {al.term}
                        </Badge>
                      ))}
                    </Group>
                  </div>
                )}

                {part.colorVariants.length > 0 && (
                  <div>
                    <Text size="xs" c="dimmed" fw={600} mb={4}>
                      Color variants
                    </Text>
                    <Group gap="xs">
                      {part.colorVariants.map((cv) => (
                        <Badge key={cv.id} color="grape" variant="light">
                          {cv.colorCode ? `${cv.colorCode} ` : ''}
                          {cv.suffixCode ? `(${cv.suffixCode}) ` : ''}
                          {cv.fullNumber ? `→ ${cv.fullNumber}` : ''}
                          {cv.colorName ? ` · ${cv.colorName}` : ''}
                        </Badge>
                      ))}
                    </Group>
                  </div>
                )}

                {part.substitutes.length > 0 && (
                  <div>
                    <Text size="xs" c="dimmed" fw={600} mb={4}>
                      Substitutes
                    </Text>
                    <Group gap="xs">
                      {part.substitutes.map((s) => {
                        const statusLabel = s.isCurrent
                          ? s.primaryNumber
                            ? 'Current replacement'
                            : 'Preferred substitute'
                          : hasNumberedReplacement
                            ? 'Obsolete'
                            : 'Interchangeable';
                        return (
                          <Badge
                            key={s.partId}
                            color={s.isCurrent ? 'yellow' : hasNumberedReplacement ? 'gray' : 'teal'}
                            variant={s.isCurrent ? 'filled' : 'light'}
                            leftSection={s.isCurrent ? <IconStarFilled size={11} /> : undefined}
                            style={{ cursor: 'pointer' }}
                            title={`${statusLabel}${s.note ? ` — ${s.note}` : ''} (click to open)`}
                            onClick={() => void openPart(s.partId)}
                          >
                            {s.primaryNumber ? `${s.primaryNumber} · ` : ''}
                            {s.name} ({statusLabel})
                          </Badge>
                        );
                      })}
                    </Group>
                  </div>
                )}

                {part.placements.length > 0 && (
                  <div>
                    <Text size="xs" c="dimmed" fw={600} mb={4}>
                      Appears in ({part.placements.length})
                    </Text>
                    <Stack gap={4}>
                      {part.placements.map((pl) => (
                        <Group key={pl.assemblyItemId} gap="xs" wrap="wrap">
                          <Text size="sm">
                            <strong>{pl.machine}</strong> · {pl.assemblyCode} {pl.assemblyName} · Ref #{pl.refNo}
                          </Text>
                          {pl.applicability.map((a, k) => (
                            <ApplicabilityBadge
                              key={k}
                              number={a.number}
                              variantName={a.variantName}
                              qty={a.qty}
                              serialFrom={a.serialFrom}
                              serialTo={a.serialTo}
                            />
                          ))}
                        </Group>
                      ))}
                    </Stack>
                  </div>
                )}
              </Stack>
            </Paper>
          )}
        </Stack>
      </Card>

      {/* Active Machine Assemblies & Diagrams */}
      <Card withBorder>
        <Stack gap="md">
          <Group justify="space-between" align="center" wrap="wrap">
            <Group gap="xs">
              <ThemeIcon variant="light" size="sm">
                <IconStack2 size={14} />
              </ThemeIcon>
              <Title order={5}>
                {machine ? `Machine Catalog — ${formatMachineLabel(machine)}` : 'Machine Catalog'}
              </Title>
            </Group>
            {machine && (
              <Button
                size="xs"
                variant="default"
                leftSection={<IconPencil size={14} />}
                onClick={() => {
                  setEditingMachine(machine);
                  setMachineModalOpen(true);
                }}
              >
                Edit Machine &amp; Variants
              </Button>
            )}
          </Group>

          {!machineId ? (
            <EmptyState
              icon={<IconPhotoScan size={24} />}
              title="No machine selected"
              description="Choose a machine from the top bar or create a new one to browse its exploded diagrams."
              action={
                <Button
                  leftSection={<IconPlus size={16} />}
                  onClick={() => {
                    setEditingMachine(null);
                    setMachineModalOpen(true);
                  }}
                >
                  Create Machine
                </Button>
              }
            />
          ) : assemblies.length === 0 ? (
            <EmptyState
              icon={<IconPhotoScan size={24} />}
              title="No diagrams in this machine yet"
              description="Import a single page, a catalog PDF, or a prepared blob JSON to populate this machine's diagrams."
              action={
                onGoToImport && (
                  <Button leftSection={<IconUpload size={16} />} onClick={() => onGoToImport('single')}>
                    Import Catalog Pages
                  </Button>
                )
              }
            />
          ) : (
            <>
              <SimpleGrid cols={{ base: 2, sm: 4 }} spacing="xs">
                <StatTile label="Total Diagrams" value={assemblies.length} />
                <StatTile label="Engine Group" value={nEngine} />
                <StatTile label="Frame Group" value={nFrame} />
                <StatTile label="Variants" value={variants.length} />
              </SimpleGrid>

              <Group align="flex-end" wrap="wrap">
                <Select
                  label="Diagram / Assembly"
                  placeholder="Pick an assembly to inspect…"
                  data={groupedAssemblies}
                  value={asmId}
                  onChange={(id) =>
                    void openAssembly(id, {
                      variantId: variantId ?? undefined,
                      serial: serial.trim() || undefined,
                    })
                  }
                  searchable
                  w={{ base: '100%', sm: 380 }}
                />
                {variants.length > 0 && (
                  <>
                    <Select
                      label="Filter by Variant"
                      placeholder="All variants"
                      data={variants.map((v) => ({ value: v.id, label: v.name }))}
                      value={variantId}
                      onChange={(v) => applyFilter(v, serial)}
                      clearable
                      w={170}
                    />
                    <TextInput
                      label="Frame Serial"
                      placeholder="e.g. 1008001"
                      value={serial}
                      onChange={(e) => setSerial(e.currentTarget.value)}
                      onBlur={(e) => applyFilter(variantId, e.currentTarget.value)}
                      onKeyDown={(e) => {
                        if (e.key === 'Enter') applyFilter(variantId, e.currentTarget.value);
                      }}
                      w={150}
                    />
                    {filterActive && (
                      <Button variant="subtle" color="gray" onClick={() => applyFilter(null, '')}>
                        Clear filter
                      </Button>
                    )}
                  </>
                )}
                {full && onEditDots && (
                  <Button
                    variant="light"
                    leftSection={<IconMapPin size={15} />}
                    onClick={() => onEditDots(full.assembly.id)}
                  >
                    Edit Dots
                  </Button>
                )}
              </Group>

              {browseErr && (
                <Alert color="red" variant="light">
                  {browseErr}
                </Alert>
              )}

              {loadingFull && (
                <Stack gap={6}>
                  <Skeleton height={28} />
                  <Skeleton height={28} />
                  <Skeleton height={28} />
                </Stack>
              )}

              {full && !loadingFull && unmappedCount > 0 && (
                <Alert
                  color="orange"
                  variant="light"
                  icon={<IconAlertTriangle size={16} />}
                  title={`${unmappedCount} of ${full.items.length} part position${unmappedCount === 1 ? '' : 's'} have no diagram dot yet`}
                >
                  <Group justify="space-between" align="center" wrap="wrap" gap="xs">
                    <Text size="xs">
                      Clerks can still see unmapped parts in the mobile Parts List, or you can place their callout dots
                      in Dot Mapping.
                    </Text>
                    {onEditDots && (
                      <Button size="xs" variant="light" color="orange" onClick={() => onEditDots(full.assembly.id)}>
                        Map missing dots
                      </Button>
                    )}
                  </Group>
                </Alert>
              )}

              {full && !loadingFull && full.assembly.imageRef && (
                <div>
                  <Text size="xs" c="dimmed" mb={6}>
                    Click any numbered dot to highlight its part in the table below (or click a table row to locate its
                    dot).
                  </Text>
                  <div className="canvas-frame">
                    <div className="canvas canvas-readonly" style={{ maxWidth: 880 }}>
                      <img src={imageUrl(full.assembly.id)} alt={`${full.assembly.code} diagram`} draggable={false} />
                      {full.items.flatMap((it) => {
                        const isSelected = selectedItemId === it.id;
                        const isDimmed = filterActive && it.resolutions.length === 0;
                        return it.dots.map((d, k) => (
                          <div
                            key={`${it.id}-${k}`}
                            className={`marker${isSelected ? ' marker-active' : ''}${isDimmed && !isSelected ? ' marker-dimmed' : ''}`}
                            style={{ left: `${d.x * 100}%`, top: `${d.y * 100}%` }}
                            title={`Ref #${it.refNo} — ${it.part?.nameNormalized ?? it.part?.nameRaw ?? 'Part'}`}
                            onClick={() => setSelectedItemId((cur) => (cur === it.id ? null : it.id))}
                          >
                            {it.refNo}
                          </div>
                        ));
                      })}
                    </div>
                  </div>
                </div>
              )}

              {full && !loadingFull && (
                <Table.ScrollContainer minWidth={600}>
                  <Table withTableBorder striped highlightOnHover>
                    <Table.Thead>
                      <Table.Tr>
                        <Table.Th w={68}>Ref</Table.Th>
                        <Table.Th>Part</Table.Th>
                        <Table.Th>Applies to (Number · Variant · Qty)</Table.Th>
                        <Table.Th w={110}>Dots</Table.Th>
                      </Table.Tr>
                    </Table.Thead>
                    <Table.Tbody>
                      {full.items.map((it) => {
                        const isSelected = selectedItemId === it.id;
                        const displayName = it.part?.nameNormalized ?? it.part?.nameRaw ?? '—';
                        return (
                          <Table.Tr
                            key={it.id}
                            className={isSelected ? 'row-selected' : undefined}
                            style={{ cursor: 'pointer' }}
                            onClick={() => setSelectedItemId((cur) => (cur === it.id ? null : it.id))}
                          >
                            <Table.Td fw={600}>{it.refNo}</Table.Td>
                            <Table.Td>
                              <Text size="sm" fw={isSelected ? 600 : 400}>
                                {displayName}
                              </Text>
                              {it.part?.nameNormalized && it.part.nameNormalized !== it.part.nameRaw && (
                                <Text size="xs" c="dimmed">
                                  {it.part.nameRaw}
                                </Text>
                              )}
                            </Table.Td>
                            <Table.Td>
                              {it.resolutions.length === 0 ? (
                                <Text c="dimmed" size="xs">
                                  {filterActive ? 'Not used on selected variant/serial' : '—'}
                                </Text>
                              ) : (
                                <Group gap={4}>
                                  {it.resolutions.map((r: Resolution) => (
                                    <ApplicabilityBadge
                                      key={r.id}
                                      number={r.partNumberValue}
                                      variantName={r.variantName}
                                      qty={r.qty}
                                      serialFrom={r.serialFrom}
                                      serialTo={r.serialTo}
                                    />
                                  ))}
                                </Group>
                              )}
                            </Table.Td>
                            <Table.Td>
                              {it.dots.length === 0 ? (
                                <Badge size="xs" color="orange" variant="light">
                                  Unmapped
                                </Badge>
                              ) : (
                                <Badge size="xs" color="green" variant="light">
                                  {it.dots.length} dot{it.dots.length === 1 ? '' : 's'}
                                </Badge>
                              )}
                            </Table.Td>
                          </Table.Tr>
                        );
                      })}
                    </Table.Tbody>
                  </Table>
                </Table.ScrollContainer>
              )}

              {full && !loadingFull && full.serviceItems && full.serviceItems.length > 0 && (
                <Stack gap="xs">
                  <Group gap="xs">
                    <ThemeIcon variant="light" size="sm" color="blue">
                      <IconClock size={14} />
                    </ThemeIcon>
                    <Title order={6}>Workshop Labor / FRT ({full.serviceItems.length})</Title>
                  </Group>
                  <Table withTableBorder striped>
                    <Table.Thead>
                      <Table.Tr>
                        <Table.Th w={80}>Ref</Table.Th>
                        <Table.Th>Service Item</Table.Th>
                        <Table.Th w={100}>FRT (hrs)</Table.Th>
                      </Table.Tr>
                    </Table.Thead>
                    <Table.Tbody>
                      {full.serviceItems.map((svc) => (
                        <Table.Tr key={svc.id}>
                          <Table.Td>{svc.refNo ?? '—'}</Table.Td>
                          <Table.Td>
                            {svc.name}
                            {svc.note && (
                              <Text size="xs" c="dimmed">
                                {svc.note}
                              </Text>
                            )}
                          </Table.Td>
                          <Table.Td>{svc.frtHours != null ? `${svc.frtHours.toFixed(1)} h` : '—'}</Table.Td>
                        </Table.Tr>
                      ))}
                    </Table.Tbody>
                  </Table>
                </Stack>
              )}
            </>
          )}
        </Stack>
      </Card>

      <MachineModal
        opened={machineModalOpen}
        onClose={() => setMachineModalOpen(false)}
        machine={editingMachine}
        variants={variants}
        onSaved={onMachinesChanged}
        onDeleted={onMachinesChanged}
        onVariantAdded={() => machineId && loadMachineData(machineId)}
      />

      <CreatePartModal
        opened={createPartOpen}
        onClose={closeCreatePart}
        defaultNumber={lookupNo.trim()}
        onCreated={(partId, num) => {
          setLookupNo(num);
          void openPart(partId);
        }}
      />
    </Stack>
  );
}
