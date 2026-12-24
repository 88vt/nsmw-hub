import { defineCollection } from 'astro:content';
import { glob } from 'astro/loaders';
import { z } from 'astro/zod';

export const collections = {
  journal: defineCollection({
    loader: glob({ base: './src/journal', pattern: '*.md' }),
    schema: z.object({ title: z.string().min(1), updated: z.coerce.date() }),
  }),
};
