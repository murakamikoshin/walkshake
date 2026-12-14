import tailwindcss from '@tailwindcss/vite';

export default {
  framework: '@storybook/react-vite',
  stories: ['../*.stories.jsx'],
  staticDirs: [{ from: '../../ui', to: '/ui' }],
  async viteFinal(config) {
    config.plugins.push(tailwindcss());
    return config;
  },
};
