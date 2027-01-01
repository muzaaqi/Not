ALTER TABLE "notes" ADD COLUMN "is_context" boolean DEFAULT false NOT NULL;--> statement-breakpoint
UPDATE "notes" SET "is_context" = true WHERE "id" IN (
	SELECT DISTINCT ON ("project_id") "id"
	FROM "notes"
	WHERE "pinned_at" IS NOT NULL AND "deleted_at" IS NULL
	ORDER BY "project_id", "pinned_at" DESC, "updated_at" DESC, "id" DESC
);--> statement-breakpoint
CREATE UNIQUE INDEX "notes_one_context_per_project" ON "notes" ("project_id") WHERE "is_context" AND "deleted_at" IS NULL;
