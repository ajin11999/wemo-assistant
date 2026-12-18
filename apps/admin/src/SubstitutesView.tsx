import { useEffect, useState } from 'react';
import {
  ActionIcon,
  Alert,
  Badge,
  Button,
  Card,
  Group,
  Paper,
  Stack,
  Text,
  TextInput,
  ThemeIcon,
  Title,
} from '@mantine/core';
import { useDisclosure } from '@mantine/hooks';
import {
  IconArrowsExchange,
  IconInfoCircle,
  IconPlus,
  IconSearch,
  IconStar,
  IconStarFilled,
  IconX,
} from '@tabler/icons-react';
import { api } from './api';
import { CreatePartModal, PageHeader } from './components/UiHelpers';
import { notifyError, notifySuccess } from './notify';
import type { PartFull, SearchResult } from './types';

function PartPicker({
  label,
  placeholder,
  onPick,
  onCreateNew,
  excludeId,
}: {
  label: string;
  placeholder: string;
  onPick: (partId: string) => void;
  onCreateNew?: (query: string) => void;
  excludeId?: string;
}) {
  const [q, setQ] = useState('');
  const [results, setResults] = useState<SearchResult[]>([]);
  const [state, setState] = useState<'idle' | 'loading' | 'notfound'>('idle');

  async function search() {
    if (!q.trim()) return;
    setResults([]);
    setState('loading');
    try {
      const { results } = await api.searchParts(q.trim());
      const filtered = results.filter((r) => r.partId !== excludeId);
      setResults(filtered);
      setState(filtered.length === 0 ? 'notfound' : 'idle');
    } catch (e) {
      setState('idle');
      notifyError('Search failed', e instanceof Error ? e.message : String(e));
    }
  }

  return (
    <Stack gap="xs">
      <Group align="flex-end" wrap="wrap">
        <TextInput
          label={label}
          placeholder={placeholder}
          value={q}
          onChange={(e) => setQ(e.currentTarget.value)}
          onKeyDown={(e) => {
            if (e.key === 'Enter') void search();
          }}
          style={{ flex: 1, minWidth: 260, maxWidth: 420 }}
        />
        <Button
          leftSection={<IconSearch size={16} />}
          onClick={() => void search()}
          disabled={!q.trim()}
          loading={state === 'loading'}
        >
          Search
        </Button>
      </Group>

      {state === 'notfound' && (
        <Group gap="xs">
          <Text size="sm" c="dimmed">
            No matches for “{q.trim()}”. Try fewer characters, or create it as a new part.
          </Text>
          {onCreateNew && (
            <Button
              size="compact-xs"
              variant="light"
              leftSection={<IconPlus size={12} />}
              onClick={() => onCreateNew(q.trim())}
            >
              Create new part
            </Button>
          )}
        </Group>
      )}

      {results.length > 0 && (
        <Group gap={6}>
          {results.map((r) => (
            <Button
              key={r.partId}
              size="compact-xs"
              variant="light"
              onClick={() => {
                onPick(r.partId);
                setQ('');
                setResults([]);
                setState('idle');
              }}
            >
              {r.primaryNumber ? `${r.primaryNumber} · ` : ''}
              {r.name}
            </Button>
          ))}
        </Group>
      )}
    </Stack>
  );
}

export function SubstitutesView({
  initialPartId,
  onConsumedInitial,
}: {
  initialPartId?: string | null;
  onConsumedInitial?: () => void;
}) {
  const [part, setPart] = useState<PartFull | null>(null);
  const [note, setNote] = useState('');
  const [busy, setBusy] = useState(false);
  const [createOpened, { open: openCreate, close: closeCreate }] = useDisclosure(false);
  const [createDefaultNumber, setCreateDefaultNumber] = useState('');

  async function load(id: string) {
    try {
      setPart(await api.getPart(id));
    } catch (e) {
      notifyError('Could not load part', e instanceof Error ? e.message : String(e));
    }
  }

  useEffect(() => {
    if (initialPartId) {
      void load(initialPartId);
      onConsumedInitial?.();
    }
  }, [initialPartId]);

  async function addLink(otherId: string) {
    if (!part) return;
    setBusy(true);
    try {
      await api.addSubstitute(part.id, otherId, note.trim() || undefined);
      notifySuccess('Substitute linked', 'Both parts now reference each other.');
      setNote('');
      await load(part.id);
    } catch (e) {
      notifyError('Could not link substitute', e instanceof Error ? e.message : String(e));
    } finally {
      setBusy(false);
    }
  }

  async function removeLink(otherId: string) {
    if (!part) return;
    setBusy(true);
    try {
      await api.removeSubstitute(part.id, otherId);
      notifySuccess('Substitute unlinked');
      await load(part.id);
    } catch (e) {
      notifyError('Could not unlink', e instanceof Error ? e.message : String(e));
    } finally {
      setBusy(false);
    }
  }

  async function setCurrent(id: string, makeCurrent: boolean) {
    if (!part) return;
    setBusy(true);
    try {
      if (makeCurrent) await api.markCurrent(id);
      else await api.unmarkCurrent(id);
      notifySuccess(makeCurrent ? 'Marked as preferred / current replacement' : 'Cleared current marker');
      await load(part.id);
    } catch (e) {
      notifyError('Could not update', e instanceof Error ? e.message : String(e));
    } finally {
      setBusy(false);
    }
  }

  const partName = part ? part.nameNormalized ?? part.nameRaw : '';
  const hasNumberedReplacement = part
    ? (part.isCurrentReplacement && part.numbers.length > 0) ||
      part.substitutes.some((s) => s.isCurrent && !!s.primaryNumber)
    : false;

  return (
    <Stack gap="md">
      <PageHeader
        title="Substitute Parts"
        description="Link two different parts that can replace each other (e.g. OEM bearing ↔ generic 6201 2RS). Links are mutual."
        actions={
          <Button
            leftSection={<IconPlus size={16} />}
            onClick={() => {
              setCreateDefaultNumber('');
              openCreate();
            }}
          >
            Create New Part
          </Button>
        }
      />

      <Card withBorder>
        <Stack gap="sm">
          <Group gap="xs">
            <ThemeIcon variant="light" size="sm">
              <IconArrowsExchange size={14} />
            </ThemeIcon>
            <Title order={5}>Step 1 · Pick a part to manage</Title>
          </Group>
          <PartPicker
            label="Search by part number, name, or alias"
            placeholder="e.g. 91001-KCW-870, 6201 2RS, or “bearing”"
            onPick={(id) => void load(id)}
            onCreateNew={(q) => {
              setCreateDefaultNumber(q);
              openCreate();
            }}
          />
        </Stack>
      </Card>

      {part && (
        <Card withBorder>
          <Stack gap="md">
            <Group justify="space-between" align="flex-start" wrap="wrap">
              <div>
                <Group gap="sm">
                  <Title order={5}>{partName}</Title>
                  <Button
                    size="compact-xs"
                    variant={part.isCurrentReplacement ? 'filled' : 'default'}
                    color="yellow"
                    leftSection={
                      part.isCurrentReplacement ? <IconStarFilled size={12} /> : <IconStar size={12} />
                    }
                    disabled={busy}
                    onClick={() => void setCurrent(part.id, !part.isCurrentReplacement)}
                  >
                    {part.isCurrentReplacement
                      ? part.numbers.length > 0
                        ? 'Current replacement'
                        : 'Preferred substitute'
                      : 'Mark as current / preferred'}
                  </Button>
                </Group>
                <Group gap="xs" mt={6}>
                  {part.numbers.map((n) => (
                    <Badge
                      key={n.value}
                      variant={n.isPrimary ? 'filled' : 'light'}
                      color={n.kind === 'oem' ? 'wemo' : 'gray'}
                    >
                      {n.value}
                    </Badge>
                  ))}
                </Group>
              </div>
              <Button size="xs" variant="subtle" color="gray" onClick={() => setPart(null)}>
                Change part
              </Button>
            </Group>

            <div>
              <Text size="xs" c="dimmed" fw={600} mb={6}>
                Linked substitutes ({part.substitutes.length})
              </Text>
              {part.substitutes.length === 0 ? (
                <Text size="sm" c="dimmed">
                  No substitutes linked yet. Add one below.
                </Text>
              ) : (
                <Stack gap="xs">
                  <Group gap={8}>
                    {part.substitutes.map((s) => {
                      const statusLabel = s.isCurrent
                        ? s.primaryNumber
                          ? 'Current'
                          : 'Preferred'
                        : hasNumberedReplacement
                          ? 'Obsolete'
                          : 'Interchangeable';
                      return (
                        <Badge
                          key={s.partId}
                          size="lg"
                          variant={s.isCurrent ? 'filled' : 'light'}
                          color={s.isCurrent ? 'yellow' : hasNumberedReplacement ? 'gray' : 'teal'}
                          leftSection={s.isCurrent ? <IconStarFilled size={11} /> : undefined}
                          rightSection={
                            <Group gap={2} wrap="nowrap">
                              {!s.isCurrent && (
                                <ActionIcon
                                  size="xs"
                                  color="yellow"
                                  variant="transparent"
                                  aria-label={`Mark ${s.name} as current replacement`}
                                  title="Mark as current replacement"
                                  disabled={busy}
                                  onClick={(e) => {
                                    e.stopPropagation();
                                    void setCurrent(s.partId, true);
                                  }}
                                >
                                  <IconStar size={12} />
                                </ActionIcon>
                              )}
                              <ActionIcon
                                size="xs"
                                color={s.isCurrent ? 'dark' : 'gray'}
                                variant="transparent"
                                aria-label={`Unlink ${s.name}`}
                                title="Unlink substitute"
                                disabled={busy}
                                onClick={(e) => {
                                  e.stopPropagation();
                                  void removeLink(s.partId);
                                }}
                              >
                                <IconX size={12} />
                              </ActionIcon>
                            </Group>
                          }
                          style={{ cursor: 'pointer' }}
                          onClick={() => void load(s.partId)}
                        >
                          {s.primaryNumber ? `${s.primaryNumber} · ` : ''}
                          {s.name} · {statusLabel}
                        </Badge>
                      );
                    })}
                  </Group>
                  <Alert color="blue" variant="light" py="xs" icon={<IconInfoCircle size={16} />}>
                    <Text size="xs">
                      Click the <strong>★</strong> star on the part you want clerks to sell first (auto-clears the star
                      on siblings). Click any badge to inspect that substitute.
                    </Text>
                  </Alert>
                </Stack>
              )}
            </div>

            <Paper withBorder p="md" bg="var(--mantine-color-default-hover)">
              <Stack gap="sm">
                <Group gap="xs">
                  <ThemeIcon variant="light" size="sm" color="teal">
                    <IconPlus size={14} />
                  </ThemeIcon>
                  <Text fw={600} size="sm">
                    Step 2 · Link another part to “{partName}”
                  </Text>
                </Group>
                <TextInput
                  label="Link note (optional)"
                  placeholder="e.g. same fitment, newer casting, standard shop bearing"
                  value={note}
                  onChange={(e) => setNote(e.currentTarget.value)}
                  maw={420}
                />
                <PartPicker
                  label="Find the substitute part"
                  placeholder="Search by number, name, or alias"
                  onPick={(otherId) => void addLink(otherId)}
                  onCreateNew={(q) => {
                    setCreateDefaultNumber(q);
                    openCreate();
                  }}
                  excludeId={part.id}
                />
              </Stack>
            </Paper>
          </Stack>
        </Card>
      )}

      <CreatePartModal
        opened={createOpened}
        onClose={closeCreate}
        defaultNumber={createDefaultNumber}
        submitLabel={part ? 'Create & Link Substitute' : 'Create & Open Part'}
        onCreated={(newPartId) => {
          if (!part) void load(newPartId);
          else void addLink(newPartId);
        }}
      />
    </Stack>
  );
}
