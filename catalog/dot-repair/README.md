# Catalog dot mapping

`diagram-dots.json` is the local package of reviewed additions. Each dot uses the center of the **printed reference number** on the exact assembly image. The top-left corner is the origin. Multiple occurrences of one reference may have separate dots. The image checksum binds the coordinates to that crop.

## Map a diagram with a low-cost vision model

Use `scripts/review-catalog-dots.py` for new or partially mapped diagrams. The prepare step uses local OCR to find text boxes. The reviewer reads a contact sheet and returns a short list of labels. The resolve step computes coordinates from the original pixel bounds.

1. Choose the assembly's saved `/assemblies/<id>/full` response and the corresponding `/assemblies/<id>/image`. This workspace has both under `apps/backend/backups/dot-audit`. For a page with a parts table, specify the illustration bounds in **original image pixels** using `--region LEFT TOP RIGHT BOTTOM`. For an illustration-only image, use the whole image.
2. Generate the review packet. This example replays the two CB150 Verza E-23 references from the saved catalog snapshot. For new work, add `--plan "$plan"` to prepare so it skips staged references. The first run of `uv` needs the Python packages installed or cached.

   ```sh
   audit=apps/backend/backups/dot-audit
   id=d6dce382-e6d9-4a33-8b1f-2bfcf39091c4
   plan=catalog/dot-repair/diagram-dots.json
   uv run scripts/review-catalog-dots.py prepare \
     "$audit/rows/$id.json" "$audit/images/$id.png" scratch/dots \
     --region 0 0 876 475
   ```

3. Give the reviewer the PNG sheet(s), packet ID and eligible refs printed by the command. Ask it to read the complete printed ref **centered between the orange ticks**. Omit uncertain crops, fragments of longer numbers, drawing codes, and table entries. Each tile has its own ID, including repeated callouts. An empty response is valid. A reply identifying refs 1 and 2 has this shape.

   ```json
   {"packet":"<packet ID>","labels":{"1":"1","2":"2"}}
   ```

4. Save the reply as `scratch/dots/reply.json`. Pass the generated packet JSON, the reply, and the original image to produce a **new** package file.

   ```sh
   uv run scripts/review-catalog-dots.py resolve \
     "scratch/dots/$packet.json" scratch/dots/reply.json "$audit/images/$id.png" \
     scratch/dots/reviewed-plan.json --plan "$plan"
   ```

   Set `packet` to the ID printed by the prepare step. Validate the output with `node scripts/apply-catalog-dots.mjs --validate scratch/dots/reviewed-plan.json` before replacing the local plan. The resolver checks the packet and image fingerprints and keeps existing planned and previously mapped references. The review workflow runs locally and requires no model credentials.

## Manual review

Use `unresolved.csv` to choose diagrams with outstanding references. The queue lists unique known references. A parts table can also contain variant-specific entries and references on continuation pages. If a printed number is clipped, look at the source PDF before deciding whether the catalog image needs a new crop. Use the admin dot editor for a clear label that OCR missed. If an assembly has no item rows, identify its reference-to-part relationships from the source catalog first.

`node scripts/apply-catalog-dots.mjs` validates the local package. Publishing is a separate, explicit `--apply` operation.

## Standard substitutes

`standard-substitutes.json` records the published custom main substitutes. The names retain the catalog bearing designation or the flange bolt dimensions. Special bearings require individual matching.
