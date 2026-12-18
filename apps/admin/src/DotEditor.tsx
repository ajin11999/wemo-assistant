import { useEffect, useMemo, useRef, useState, type MouseEvent } from 'react';
import {
  Alert,
  Badge,
  Box,
  Button,
  Card,
  FileButton,
  Group,
  Modal,
  ScrollArea,
  SegmentedControl,
  Select,
  Stack,
  Switch,
  Text,
  ThemeIcon,
} from '@mantine/core';
import {
  IconArrowBackUp,
  IconDeviceFloppy,
  IconMapPin,
  IconPhotoUp,
  IconTrash,
} from '@tabler/icons-react';
import { api, imageUrl } from './api';
import { ActiveMachineBanner, ConfirmModal, PageHeader } from './components/UiHelpers';
import { b64of, fileToDataUrl, imageMeta } from './ingest-helpers';
import { notifyError, notifySuccess } from './notify';
import type { Assembly, EditorDot, FullItem, Machine } from './types';

function dotsEqual(a: EditorDot[], b: EditorDot[]): boolean {
  if (a.length !== b.length) return false;
  for (let i = 0; i < a.length; i++) {
    if (
      a[i].assemblyItemId !== b[i].assemblyItemId ||
      Math.abs(a[i].x - b[i].x) > 1e-6 ||
      Math.abs(a[i].y - b[i].y) > 1e-6
    ) {
      return false;
    }
  }
  return true;
}

export function DotEditor({
  machineId,
  machine,
  refreshKey,
  initialAssemblyId,
  onConsumedInitial,
  onGoToBrowse,
}: {
  machineId: string;
  machine?: Machine;
  refreshKey: number;
  initialAssemblyId?: string | null;
  onConsumedInitial?: () => void;
  onGoToBrowse?: () => void;
}) {
  const [assemblies, setAssemblies] = useState<Assembly[]>([]);
  const [asmId, setAsmId] = useState<string | null>(null);
  const [items, setItems] = useState<FullItem[]>([]);
  const [dots, setDots] = useState<EditorDot[]>([]);
  const [savedDots, setSavedDots] = useState<EditorDot[]>([]);
  const [selItem, setSelItem] = useState('');
  const [filter, setFilter] = useState<'all' | 'unmapped'>('all');
  const [autoAdvance, setAutoAdvance] = useState(true);
  const [hasImage, setHasImage] = useState(false);
  const [imgV, setImgV] = useState(0);
  const [busy, setBusy] = useState<'idle' | 'uploading' | 'saving'>('idle');
  const [confirmClear, setConfirmClear] = useState(false);
  const [pendingSwitchId, setPendingSwitchId] = useState<string | null>(null);
  const canvasRef = useRef<HTMLDivElement>(null);

  const currentAsm = useMemo(() => assemblies.find((a) => a.id === asmId), [assemblies, asmId]);
  const dirty = useMemo(() => !dotsEqual(dots, savedDots), [dots, savedDots]);

  useEffect(() => {
    setAsmId(null);
    setItems([]);
    setDots([]);
    setSavedDots([]);
    if (!machineId) {
      setAssemblies([]);
      return;
    }
    api
      .listAssemblies(machineId)
      .then((list) => {
        setAssemblies(list);
        if (initialAssemblyId && list.some((a) => a.id === initialAssemblyId)) {
          void loadAssembly(initialAssemblyId);
          onConsumedInitial?.();
        }
      })
      .catch((e) => notifyError('Could not load assemblies', String(e)));
  }, [machineId, refreshKey]);

  async function loadAssembly(id: string | null) {
    setAsmId(id);
    if (!id) {
      setItems([]);
      setDots([]);
      setSavedDots([]);
      return;
    }
    try {
      const full = await api.getAssemblyFull(id);
      const initialDots = full.items.flatMap((it) => it.dots.map((d) => ({ assemblyItemId: it.id, x: d.x, y: d.y })));
      setItems(full.items);
      // Prefer selecting the first unmapped ref so the admin can start clicking immediately
      const firstUnmapped = full.items.find((it) => it.dots.length === 0);
      setSelItem(firstUnmapped?.id ?? full.items[0]?.id ?? '');
      setDots(initialDots);
      setSavedDots(initialDots);
      setHasImage(!!full.assembly.imageRef);
      setImgV((v) => v + 1);
    } catch (e) {
      notifyError('Could not load assembly', e instanceof Error ? e.message : String(e));
    }
  }

  function requestOpenAssembly(id: string | null) {
    if (dirty && id !== asmId) {
      setPendingSwitchId(id ?? '__clear__');
      return;
    }
    void loadAssembly(id);
  }

  const refByItem = useMemo(() => new Map(items.map((it) => [it.id, it.refNo])), [items]);
  const selectedItemObj = useMemo(() => items.find((it) => it.id === selItem) ?? null, [items, selItem]);

  const dotsCountByItem = useMemo(() => {
    const m = new Map<string, number>();
    for (const d of dots) m.set(d.assemblyItemId, (m.get(d.assemblyItemId) ?? 0) + 1);
    return m;
  }, [dots]);

  const unmappedCount = useMemo(
    () => items.filter((it) => (dotsCountByItem.get(it.id) ?? 0) === 0).length,
    [items, dotsCountByItem],
  );

  const visibleItems = useMemo(
    () => (filter === 'unmapped' ? items.filter((it) => (dotsCountByItem.get(it.id) ?? 0) === 0) : items),
    [items, filter, dotsCountByItem],
  );

  function onCanvasClick(e: MouseEvent<HTMLDivElement>) {
    if (!selItem || !canvasRef.current) return;
    const rect = canvasRef.current.getBoundingClientRect();
    const x = (e.clientX - rect.left) / rect.width;
    const y = (e.clientY - rect.top) / rect.height;
    if (x < 0 || x > 1 || y < 0 || y > 1) return;
    const nextDots = [...dots, { assemblyItemId: selItem, x, y }];
    setDots(nextDots);

    if (autoAdvance) {
      const counts = new Map(dotsCountByItem);
      counts.set(selItem, (counts.get(selItem) ?? 0) + 1);
      const curIdx = items.findIndex((it) => it.id === selItem);
      const nextUnmapped =
        items.slice(curIdx + 1).find((it) => (counts.get(it.id) ?? 0) === 0) ??
        items.slice(0, Math.max(0, curIdx)).find((it) => (counts.get(it.id) ?? 0) === 0);
      if (nextUnmapped) setSelItem(nextUnmapped.id);
    }
  }

  function removeDot(idx: number, e: MouseEvent) {
    e.stopPropagation();
    const removed = dots[idx];
    setDots((d) => d.filter((_, i) => i !== idx));
    if (removed) setSelItem(removed.assemblyItemId);
  }

  function undoLastDot() {
    setDots((d) => d.slice(0, -1));
  }

  async function onImage(file: File | null) {
    if (!file || !asmId) return;
    setBusy('uploading');
    try {
      const dataUrl = await fileToDataUrl(file);
      const { b64, mediaType } = b64of(dataUrl);
      const { w, h } = await imageMeta(dataUrl);
      await api.uploadAssemblyImage(asmId, b64, mediaType, w, h);
      setHasImage(true);
      setImgV((v) => v + 1);
      notifySuccess('Diagram image uploaded');
    } catch (e2) {
      notifyError('Upload failed', e2 instanceof Error ? e2.message : String(e2));
    } finally {
      setBusy('idle');
    }
  }

  async function save() {
    if (!asmId) return;
    setBusy('saving');
    try {
      const r = await api.saveDots(asmId, dots);
      notifySuccess(`Saved ${r.count} dot${r.count === 1 ? '' : 's'}`);
      const full = await api.getAssemblyFull(asmId);
      const nextDots = full.items.flatMap((it) => it.dots.map((d) => ({ assemblyItemId: it.id, x: d.x, y: d.y })));
      setItems(full.items);
      setDots(nextDots);
      setSavedDots(nextDots);
    } catch (e) {
      notifyError('Save failed', e instanceof Error ? e.message : String(e));
    } finally {
      setBusy('idle');
    }
  }

  function handleClearCanvas() {
    setDots([]);
    setConfirmClear(false);
    notifySuccess('Canvas cleared', 'Click "Save dots" to apply, or switch away to discard.');
  }

  async function handleClearAndSave() {
    if (!asmId) return;
    setConfirmClear(false);
    setBusy('saving');
    try {
      await api.saveDots(asmId, []);
      notifySuccess('All dots cleared from database');
      const full = await api.getAssemblyFull(asmId);
      setItems(full.items);
      setDots([]);
      setSavedDots([]);
    } catch (e) {
      notifyError('Clear failed', e instanceof Error ? e.message : String(e));
    } finally {
      setBusy('idle');
    }
  }

  return (
    <Stack gap="md">
      <PageHeader
        title="Diagram Dot Mapping"
        description="Step 1: Pick an assembly. Step 2: Select a part ref on the left. Step 3: Click its balloon number on the diagram, then Save."
      />

      <ActiveMachineBanner machine={machine} purpose="Mapping dots for" onCreateMachine={onGoToBrowse} />

      {machineId && (
        <Card withBorder>
          <Group justify="space-between" wrap="wrap" gap="sm">
            <Group wrap="wrap" gap="sm">
              <Select
                placeholder="Select assembly…"
                data={assemblies.map((a) => ({
                  value: a.id,
                  label: `${a.code} · ${a.name}${a.imageRef ? '' : ' (no image)'}`,
                }))}
                value={asmId}
                onChange={requestOpenAssembly}
                searchable
                w={{ base: '100%', sm: 360 }}
              />
              {asmId && (
                <FileButton onChange={onImage} accept="image/*">
                  {(props) => (
                    <Button
                      variant="default"
                      leftSection={<IconPhotoUp size={16} />}
                      loading={busy === 'uploading'}
                      {...props}
                    >
                      {hasImage ? 'Replace image' : 'Upload diagram'}
                    </Button>
                  )}
                </FileButton>
              )}
            </Group>

            {asmId && (
              <Group gap="xs" wrap="wrap">
                {dirty && (
                  <Badge color="orange" variant="filled">
                    Unsaved changes
                  </Badge>
                )}
                <Button
                  variant="default"
                  size="sm"
                  leftSection={<IconArrowBackUp size={15} />}
                  onClick={undoLastDot}
                  disabled={dots.length === 0}
                >
                  Undo
                </Button>
                <Button
                  variant="subtle"
                  color="red"
                  size="sm"
                  leftSection={<IconTrash size={15} />}
                  onClick={() => setConfirmClear(true)}
                  disabled={dots.length === 0}
                >
                  Clear ({dots.length})
                </Button>
                <Button
                  leftSection={<IconDeviceFloppy size={16} />}
                  onClick={() => void save()}
                  loading={busy === 'saving'}
                  disabled={!hasImage}
                >
                  Save dots
                </Button>
              </Group>
            )}
          </Group>
        </Card>
      )}

      {asmId && (
        <Card withBorder>
          <Stack gap="sm">
            <Group justify="space-between" align="center" wrap="wrap" gap="xs">
              {selectedItemObj ? (
                <Alert py={6} px="sm" color="wemo" variant="light" style={{ flex: 1, minWidth: 260 }}>
                  <Text size="sm">
                    <strong>Active ref #{selectedItemObj.refNo}:</strong>{' '}
                    {selectedItemObj.part?.nameNormalized ?? selectedItemObj.part?.nameRaw ?? 'Unnamed part'} — click
                    the diagram to place its dot (click any dot to remove it).
                  </Text>
                </Alert>
              ) : (
                <Text size="sm" c="dimmed">
                  Select a part ref on the left to start placing dots.
                </Text>
              )}
              <Switch
                size="xs"
                checked={autoAdvance}
                onChange={(e) => setAutoAdvance(e.currentTarget.checked)}
                label="Auto-next unmapped ref"
              />
            </Group>

            <Group align="flex-start" wrap="wrap" gap="md">
              <Stack gap="xs" w={{ base: '100%', md: 290 }}>
                <SegmentedControl
                  size="xs"
                  fullWidth
                  value={filter}
                  onChange={(v) => setFilter(v as 'all' | 'unmapped')}
                  data={[
                    { value: 'all', label: `All (${items.length})` },
                    { value: 'unmapped', label: `Unmapped (${unmappedCount})` },
                  ]}
                />

                <ScrollArea h={520} type="auto">
                  {visibleItems.length === 0 ? (
                    <Stack align="center" gap={6} pt="xl">
                      <ThemeIcon variant="light" size="lg" radius="xl" color={items.length > 0 ? 'green' : 'wemo'}>
                        <IconMapPin size={20} />
                      </ThemeIcon>
                      <Text size="sm" c="dimmed" ta="center">
                        {items.length === 0
                          ? 'No part positions yet — import a page for this assembly first.'
                          : 'Every part position has at least one dot!'}
                      </Text>
                    </Stack>
                  ) : (
                    <Stack gap={4}>
                      {visibleItems.map((it) => {
                        const cnt = dotsCountByItem.get(it.id) ?? 0;
                        const active = it.id === selItem;
                        return (
                          <Button
                            key={it.id}
                            fullWidth
                            size="xs"
                            justify="space-between"
                            variant={active ? 'filled' : 'default'}
                            rightSection={
                              <Badge
                                size="xs"
                                variant={active ? 'white' : 'light'}
                                color={active ? 'dark' : cnt === 0 ? 'orange' : 'green'}
                              >
                                {cnt}
                              </Badge>
                            }
                            onClick={() => setSelItem(it.id)}
                            styles={{ label: { overflow: 'hidden', textOverflow: 'ellipsis' } }}
                          >
                            #{it.refNo} · {it.part?.nameNormalized ?? it.part?.nameRaw ?? ''}
                          </Button>
                        );
                      })}
                    </Stack>
                  )}
                </ScrollArea>
              </Stack>

              <Box style={{ flex: 1, minWidth: 300 }}>
                {hasImage ? (
                  <div className="canvas-frame">
                    <div className="canvas" ref={canvasRef} onClick={onCanvasClick}>
                      <img src={`${imageUrl(asmId)}?v=${imgV}`} alt="diagram" draggable={false} />
                      {dots.map((d, i) => {
                        const isSelected = d.assemblyItemId === selItem;
                        return (
                          <div
                            key={`${d.assemblyItemId}-${i}`}
                            className={`marker${isSelected ? ' marker-active' : ''}`}
                            style={{ left: `${d.x * 100}%`, top: `${d.y * 100}%` }}
                            title={`Ref #${refByItem.get(d.assemblyItemId) ?? '?'} — click to remove`}
                            onClick={(e) => removeDot(i, e)}
                          >
                            {refByItem.get(d.assemblyItemId) ?? '?'}
                          </div>
                        );
                      })}
                    </div>
                  </div>
                ) : (
                  <Stack align="center" gap="xs" py="xl">
                    <ThemeIcon variant="light" size="xl" radius="xl">
                      <IconPhotoUp size={24} />
                    </ThemeIcon>
                    <Text fw={500}>No diagram image uploaded yet</Text>
                    <Text size="sm" c="dimmed">
                      Upload a cropped diagram image above to start placing balloon dots.
                    </Text>
                  </Stack>
                )}
              </Box>
            </Group>
          </Stack>
        </Card>
      )}

      <Modal
        opened={confirmClear}
        onClose={() => setConfirmClear(false)}
        title="Clear all dots?"
        centered
        size="sm"
      >
        <Stack gap="sm">
          <Text size="sm">
            Clear all <strong>{dots.length}</strong> dots for{' '}
            <strong>
              {currentAsm?.code} · {currentAsm?.name}
            </strong>
            ?
          </Text>
          <Text size="xs" c="dimmed">
            “Clear canvas” lets you re-place dots before saving. “Clear &amp; save now” deletes them from the database
            immediately.
          </Text>
          <Group justify="flex-end" gap="xs" mt="sm">
            <Button variant="default" size="xs" onClick={() => setConfirmClear(false)}>
              Cancel
            </Button>
            <Button variant="light" color="red" size="xs" onClick={handleClearCanvas}>
              Clear canvas
            </Button>
            <Button color="red" size="xs" onClick={() => void handleClearAndSave()} loading={busy === 'saving'}>
              Clear &amp; save now
            </Button>
          </Group>
        </Stack>
      </Modal>

      <ConfirmModal
        opened={pendingSwitchId !== null}
        onClose={() => setPendingSwitchId(null)}
        title="Discard unsaved dots?"
        confirmLabel="Discard changes"
        onConfirm={() => {
          const target = pendingSwitchId === '__clear__' ? null : pendingSwitchId;
          setPendingSwitchId(null);
          void loadAssembly(target);
        }}
        message="You have unsaved dot changes on this diagram. Switching assemblies now will discard them."
      />
    </Stack>
  );
}
