import { useCallback, useEffect, useState } from 'react';
import {
  ActionIcon,
  Alert,
  AppShell,
  Badge,
  Burger,
  Button,
  Combobox,
  Container,
  Divider,
  Group,
  Input,
  InputBase,
  MantineProvider,
  NavLink,
  ScrollArea,
  Stack,
  Text,
  ThemeIcon,
  Title,
  Tooltip,
  useCombobox,
  useMantineColorScheme,
} from '@mantine/core';
import { useDisclosure } from '@mantine/hooks';
import { Notifications } from '@mantine/notifications';
import {
  IconAlertTriangle,
  IconArrowsExchange,
  IconCheck,
  IconEngine,
  IconMapPin,
  IconMoon,
  IconSearch,
  IconSettings,
  IconSparkles,
  IconSun,
  IconUpload,
  IconUsers,
} from '@tabler/icons-react';
import { api, getToken } from './api';
import { formatMachineLabel } from './components/UiHelpers';
import { notifyError } from './notify';
import { theme } from './theme';
import type { Machine } from './types';
import { BrowseView } from './BrowseView';
import { DotEditor } from './DotEditor';
import { SubstitutesView } from './SubstitutesView';
import { ImportHub, type ImportMode } from './ImportHub';
import { CustomersView } from './CustomersView';
import { AssistantView } from './AssistantView';
import { SettingsView } from './SettingsView';

type Section = 'browse' | 'dots' | 'substitutes' | 'import' | 'customers' | 'assistant' | 'settings';

function readInitialNav(): { section: Section; importMode: ImportMode } {
  const saved = localStorage.getItem('wemo.tab') || 'browse';
  if (saved === 'ingest') return { section: 'import', importMode: 'single' };
  if (saved === 'batch') return { section: 'import', importMode: 'batch' };
  if (saved === 'blob') return { section: 'import', importMode: 'blob' };
  if (saved === 'color') return { section: 'import', importMode: 'color' };
  const valid: Section[] = ['browse', 'dots', 'substitutes', 'import', 'customers', 'assistant', 'settings'];
  const savedMode = (localStorage.getItem('wemo.importMode') as ImportMode) || 'single';
  return {
    section: valid.includes(saved as Section) ? (saved as Section) : 'browse',
    importMode: ['single', 'batch', 'blob', 'color'].includes(savedMode) ? savedMode : 'single',
  };
}

function MachinePicker({
  machines,
  value,
  onChange,
}: {
  machines: Machine[];
  value: string;
  onChange: (id: string) => void;
}) {
  const [search, setSearch] = useState('');
  const combobox = useCombobox({
    onDropdownClose: () => {
      combobox.resetSelectedOption();
      setSearch('');
    },
  });

  const active = machines.find((m) => m.id === value);
  const query = search.trim().toLowerCase();
  const filtered = query
    ? machines.filter((m) => formatMachineLabel(m).toLowerCase().includes(query))
    : machines;

  return (
    <Combobox
      store={combobox}
      keepMounted={false}
      withinPortal
      onOptionSubmit={(val) => {
        onChange(val);
        combobox.closeDropdown();
      }}
    >
      <Combobox.Target targetType="button" withExpandedAttribute>
        <InputBase
          component="button"
          type="button"
          pointer
          aria-label="Active machine"
          rightSection={<Combobox.Chevron />}
          rightSectionPointerEvents="none"
          onClick={() => combobox.toggleDropdown()}
          w={{ base: 170, sm: 260, md: 300 }}
          styles={{ input: { overflow: 'hidden', textAlign: 'left' } }}
        >
          {active ? (
            <Text size="sm" truncate="end" component="span" style={{ display: 'block' }}>
              {formatMachineLabel(active)}
            </Text>
          ) : (
            <Input.Placeholder>Select machine…</Input.Placeholder>
          )}
        </InputBase>
      </Combobox.Target>

      <Combobox.Dropdown>
        {machines.length > 0 && (
          <Combobox.Search
            type="search"
            aria-label="Filter machines"
            name="wemo-machine-filter"
            autoComplete="off"
            spellCheck={false}
            autoCorrect="off"
            autoCapitalize="off"
            data-1p-ignore="true"
            data-lpignore="true"
            data-bwignore="true"
            data-form-type="other"
            leftSection={<IconSearch size={14} />}
            value={search}
            onChange={(e) => {
              setSearch(e.currentTarget.value);
              combobox.resetSelectedOption();
            }}
            placeholder="Filter machines…"
          />
        )}
        <Combobox.Options>
          <ScrollArea.Autosize mah={280} type="scroll">
            {filtered.length > 0 ? (
              filtered.map((m) => {
                const label = formatMachineLabel(m);
                const selected = m.id === value;
                return (
                  <Combobox.Option key={m.id} value={m.id} active={selected}>
                    <Group gap="xs" justify="space-between" wrap="nowrap">
                      <Text size="sm" truncate="end">
                        {label}
                      </Text>
                      {selected && <IconCheck size={14} style={{ flexShrink: 0 }} />}
                    </Group>
                  </Combobox.Option>
                );
              })
            ) : (
              <Combobox.Empty>
                {machines.length === 0 ? 'No machines — create one in Browse' : 'No matching machines'}
              </Combobox.Empty>
            )}
          </ScrollArea.Autosize>
        </Combobox.Options>
      </Combobox.Dropdown>
    </Combobox>
  );
}

function ColorSchemeToggle() {
  const { colorScheme, toggleColorScheme } = useMantineColorScheme();
  return (
    <Tooltip label={colorScheme === 'dark' ? 'Switch to light mode' : 'Switch to dark mode'}>
      <ActionIcon
        variant="default"
        size="lg"
        aria-label="Toggle color scheme"
        onClick={() => toggleColorScheme()}
      >
        {colorScheme === 'dark' ? <IconSun size={18} /> : <IconMoon size={18} />}
      </ActionIcon>
    </Tooltip>
  );
}

function Shell() {
  const initial = readInitialNav();
  const [navOpened, { toggle: toggleNav, close: closeNav }] = useDisclosure(false);
  const [machines, setMachines] = useState<Machine[]>([]);
  const [machineId, setMachineIdState] = useState(() => localStorage.getItem('wemo.machineId') ?? '');
  const [section, setSectionState] = useState<Section>(initial.section);
  const [importMode, setImportModeState] = useState<ImportMode>(initial.importMode);
  const [refreshKey, setRefreshKey] = useState(0);

  // Cross-screen deep links (e.g. Browse -> Dot Mapping for a specific assembly)
  const [focusAssemblyId, setFocusAssemblyId] = useState<string | null>(null);
  const [focusPartId, setFocusPartId] = useState<string | null>(null);

  // Auth status so users aren't surprised by 401s after filling a form
  const [authStatus, setAuthStatus] = useState<'checking' | 'ok' | 'unauthenticated'>('checking');
  const [authVersion, setAuthVersion] = useState(0);

  const setMachineId = (id: string) => {
    setMachineIdState(id);
    localStorage.setItem('wemo.machineId', id);
  };

  const go = (next: Section) => {
    setSectionState(next);
    localStorage.setItem('wemo.tab', next);
    closeNav();
  };

  const setImportMode = (m: ImportMode) => {
    setImportModeState(m);
    localStorage.setItem('wemo.importMode', m);
  };

  const refreshMachines = useCallback(async () => {
    try {
      const m = await api.listMachines();
      m.sort((a, b) => `${a.brand} ${a.model}`.localeCompare(`${b.brand} ${b.model}`));
      setMachines(m);
      setMachineIdState((cur) => (m.some((x) => x.id === cur) ? cur : m[0]?.id ?? ''));
    } catch (e) {
      notifyError('Could not load machines', e instanceof Error ? e.message : String(e));
    }
  }, []);

  const checkAuth = useCallback(async () => {
    if (!getToken().trim()) {
      setAuthStatus('unauthenticated');
      return;
    }
    try {
      await api.checkAuth();
      setAuthStatus('ok');
    } catch {
      setAuthStatus('unauthenticated');
    }
  }, []);

  useEffect(() => {
    void refreshMachines();
    void checkAuth();
  }, [refreshMachines, checkAuth]);

  const handleAuthChecked = (ok: boolean) => {
    setAuthStatus(ok ? 'ok' : 'unauthenticated');
    setAuthVersion((v) => v + 1);
  };

  const bump = () => setRefreshKey((v) => v + 1);
  const activeMachine = machines.find((m) => m.id === machineId);

  return (
    <AppShell
      header={{ height: 60 }}
      navbar={{ width: 244, breakpoint: 'sm', collapsed: { mobile: !navOpened } }}
      padding="md"
    >
      <AppShell.Header>
        <Group justify="space-between" align="center" h="100%" px="md" wrap="nowrap">
          <Group gap="xs" wrap="nowrap">
            <Burger opened={navOpened} onClick={toggleNav} hiddenFrom="sm" size="sm" aria-label="Toggle navigation" />
            <ThemeIcon size="md" radius="md" variant="filled">
              <IconEngine size={18} />
            </ThemeIcon>
            <Title order={4} style={{ whiteSpace: 'nowrap' }}>
              wemo · admin
            </Title>
          </Group>

          <Group gap="xs" wrap="nowrap">
            <MachinePicker machines={machines} value={machineId} onChange={setMachineId} />

            <Tooltip
              label={
                authStatus === 'ok'
                  ? 'Admin token verified — writes enabled'
                  : 'Admin token missing or invalid — click to open Settings'
              }
            >
              <Badge
                visibleFrom="md"
                variant="light"
                color={authStatus === 'ok' ? 'green' : authStatus === 'checking' ? 'gray' : 'orange'}
                leftSection={authStatus === 'ok' ? <IconCheck size={12} /> : <IconAlertTriangle size={12} />}
                style={{ cursor: 'pointer' }}
                onClick={() => go('settings')}
              >
                {authStatus === 'ok' ? 'Connected' : authStatus === 'checking' ? 'Checking…' : 'Sign in'}
              </Badge>
            </Tooltip>

            <ColorSchemeToggle />
          </Group>
        </Group>
      </AppShell.Header>

      <AppShell.Navbar p="sm">
        <Stack gap={4} h="100%" justify="space-between">
          <Stack gap={4}>
            <Text size="xs" fw={700} c="dimmed" tt="uppercase" px="xs" pt={4}>
              Catalog
            </Text>
            <NavLink
              label="Browse & Search"
              description="Machines, diagrams, parts"
              leftSection={<IconSearch size={18} />}
              active={section === 'browse'}
              onClick={() => go('browse')}
            />
            <NavLink
              label="Dot Mapping"
              description="Place diagram callouts"
              leftSection={<IconMapPin size={18} />}
              active={section === 'dots'}
              onClick={() => go('dots')}
            />
            <NavLink
              label="Substitutes"
              description="Interchange & current part"
              leftSection={<IconArrowsExchange size={18} />}
              active={section === 'substitutes'}
              onClick={() => go('substitutes')}
            />
            <NavLink
              label="Import Catalog"
              description="Page, PDF, Blob, Colors"
              leftSection={<IconUpload size={18} />}
              active={section === 'import'}
              onClick={() => go('import')}
            />

            <Divider my="xs" />

            <Text size="xs" fw={700} c="dimmed" tt="uppercase" px="xs">
              Workshop CRM
            </Text>
            <NavLink
              label="Customers & Service"
              description="Bikes, records, warranties"
              leftSection={<IconUsers size={18} />}
              active={section === 'customers'}
              onClick={() => go('customers')}
            />

            <Divider my="xs" />

            <Text size="xs" fw={700} c="dimmed" tt="uppercase" px="xs">
              Tools
            </Text>
            <NavLink
              label="AI Assistant"
              description="Draft & approve fixes"
              leftSection={<IconSparkles size={18} />}
              active={section === 'assistant'}
              onClick={() => go('assistant')}
            />
            <NavLink
              label="Settings"
              description="Token, AI keys, backup"
              leftSection={<IconSettings size={18} />}
              rightSection={
                authStatus === 'unauthenticated' ? (
                  <Badge size="xs" color="orange" variant="filled">
                    !
                  </Badge>
                ) : undefined
              }
              active={section === 'settings'}
              onClick={() => go('settings')}
            />
          </Stack>

          <Text size="xs" c="dimmed" px="xs" py={4}>
            {machines.length} machine{machines.length === 1 ? '' : 's'} in catalog
          </Text>
        </Stack>
      </AppShell.Navbar>

      <AppShell.Main>
        <Container size="xl" px={{ base: 0, sm: 'xs' }}>
          <Stack gap="md">
            {authStatus === 'unauthenticated' && section !== 'settings' && (
              <Alert
                color="orange"
                variant="light"
                icon={<IconAlertTriangle size={18} />}
                title="Admin token not verified"
              >
                <Group justify="space-between" align="center" wrap="wrap" gap="sm">
                  <Text size="sm">
                    You can browse the catalog, but saving changes, importing pages, or viewing CRM requires your Admin
                    Token.
                  </Text>
                  <Button size="xs" onClick={() => go('settings')}>
                    Open Settings
                  </Button>
                </Group>
              </Alert>
            )}

            {section === 'browse' && (
              <BrowseView
                machineId={machineId}
                machine={activeMachine}
                refreshKey={refreshKey}
                onMachinesChanged={refreshMachines}
                onGoToImport={(m) => {
                  if (m) setImportMode(m);
                  go('import');
                }}
                onEditDots={(assemblyId) => {
                  setFocusAssemblyId(assemblyId);
                  go('dots');
                }}
                onManageSubstitutes={(partId) => {
                  setFocusPartId(partId);
                  go('substitutes');
                }}
              />
            )}

            {section === 'dots' && (
              <DotEditor
                machineId={machineId}
                machine={activeMachine}
                refreshKey={refreshKey}
                initialAssemblyId={focusAssemblyId}
                onConsumedInitial={() => setFocusAssemblyId(null)}
                onGoToBrowse={() => go('browse')}
              />
            )}

            {section === 'substitutes' && (
              <SubstitutesView
                initialPartId={focusPartId}
                onConsumedInitial={() => setFocusPartId(null)}
              />
            )}

            {section === 'import' && (
              <ImportHub
                machineId={machineId}
                machine={activeMachine}
                mode={importMode}
                onModeChange={setImportMode}
                onCommitted={bump}
                onGoToBrowse={() => go('browse')}
              />
            )}

            {section === 'customers' && <CustomersView />}

            {/* Keep Assistant mounted in CSS so chat history and pending proposals survive switching pages */}
            <div style={{ display: section === 'assistant' ? 'block' : 'none' }}>
              <AssistantView />
            </div>

            {section === 'settings' && (
              <SettingsView
                authStatus={authStatus}
                authVersion={authVersion}
                onAuthChecked={handleAuthChecked}
              />
            )}
          </Stack>
        </Container>
      </AppShell.Main>
    </AppShell>
  );
}

export function App() {
  return (
    <MantineProvider theme={theme} defaultColorScheme="auto">
      <Notifications position="top-right" />
      <Shell />
    </MantineProvider>
  );
}
