import { Hono } from 'hono';
import { and, eq, isNull } from 'drizzle-orm';
import type { Bindings } from '../bindings';
import { getDb } from '../db/client';
import { customers, maintenanceItems, maintenanceRecords } from '../db/schema';
import { requireAdmin } from '../middleware/auth';

export const statsRoute = new Hono<{ Bindings: Bindings }>();

// Brand usage statistics (admin only)
statsRoute.get('/records/brands', requireAdmin, async (c) => {
  const db = getDb(c.env);
  const limit = Math.min(Number(c.req.query('limit')) || 20, 100);

  const allItems = await db
    .select({ brand: maintenanceItems.brand })
    .from(maintenanceItems)
    .where(isNull(maintenanceItems.deletedAt))
    .limit(limit * 10);

  const brandCounts: Record<string, number> = {};

  for (const item of allItems) {
    const b = item.brand?.trim();
    if (b) {
      brandCounts[b] = (brandCounts[b] || 0) + 1;
    }
  }

  const brands = Object.entries(brandCounts)
    .map(([brand, count]) => ({ brand, count }))
    .sort((a, b) => b.count - a.count)
    .slice(0, limit);

  return c.json({ brands });
});

// Expiring warranties (admin only)
statsRoute.get('/warranty/expiring', requireAdmin, async (c) => {
  const db = getDb(c.env);
  const days = Number(c.req.query('days')) || 30;
  const limit = Math.min(Number(c.req.query('limit')) || 50, 500);

  const now = Date.now();
  const expiryThreshold = now + days * 24 * 60 * 60 * 1000;

  const rows = await db
    .select({
      item: maintenanceItems,
      recordDescription: maintenanceRecords.description,
      recordDate: maintenanceRecords.date,
      customerId: customers.id,
      customerName: customers.name,
      customerPhone: customers.phone,
    })
    .from(maintenanceItems)
    .leftJoin(maintenanceRecords, eq(maintenanceRecords.id, maintenanceItems.maintenanceRecordId))
    .leftJoin(customers, eq(customers.id, maintenanceRecords.customerId))
    .where(and(
      isNull(maintenanceItems.deletedAt),
      isNull(maintenanceRecords.deletedAt),
      eq(maintenanceItems.hasWarranty as any, 1),
    ))
    .limit(limit);

  const expiring = [];
  for (const row of rows) {
    const expiryDate = Number(row.item.warrantyExpiryDate) || 0;
    const daysUntilExpiry = Math.ceil((expiryDate - now) / (24 * 60 * 60 * 1000));

    if (expiryDate > now && expiryDate <= expiryThreshold) {
      expiring.push({
        ...row.item,
        recordDescription: row.recordDescription ?? null,
        recordDate: row.recordDate ?? null,
        customerId: row.customerId ?? null,
        customerName: row.customerName ?? null,
        customerPhone: row.customerPhone ?? null,
        daysUntilExpiry,
        expiryDate: new Date(expiryDate).toISOString(),
      });
    }
  }

  expiring.sort((a, b) => a.daysUntilExpiry - b.daysUntilExpiry);

  return c.json({ expiring, daysThreshold: days, count: expiring.length });
});