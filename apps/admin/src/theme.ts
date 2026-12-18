import { createTheme, type MantineColorsTuple } from '@mantine/core';

// "wemo" — warm workshop amber. High-contrast shades across light & dark schemes;
// red is strictly reserved for destructive/error states.
const wemo: MantineColorsTuple = [
  '#fff4e6',
  '#ffe8cc',
  '#ffd8a8',
  '#ffc078',
  '#ffa94d',
  '#ff922b',
  '#fd7e14',
  '#f76707',
  '#e8590c',
  '#d9480f',
];

export const theme = createTheme({
  colors: { wemo },
  primaryColor: 'wemo',
  primaryShade: { light: 7, dark: 6 },
  defaultRadius: 'md',
  fontFamily:
    '-apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, "Helvetica Neue", Arial, sans-serif',
  headings: { fontWeight: '650' },
  components: {
    Card: {
      defaultProps: {
        radius: 'md',
        padding: 'md',
      },
    },
    Paper: {
      defaultProps: {
        radius: 'md',
      },
    },
    Modal: {
      defaultProps: {
        radius: 'md',
        centered: true,
      },
    },
    Button: {
      defaultProps: {
        radius: 'md',
      },
    },
    Select: {
      defaultProps: {
        autoComplete: 'off',
        'data-1p-ignore': 'true',
        'data-lpignore': 'true',
        'data-bwignore': 'true',
        'data-form-type': 'other',
      },
    },
  },
});
