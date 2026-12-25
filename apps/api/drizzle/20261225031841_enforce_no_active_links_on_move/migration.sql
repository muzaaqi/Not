CREATE FUNCTION "enforce_no_active_links_on_move"()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
	IF NEW."project_id" IS NOT DISTINCT FROM OLD."project_id" THEN
		RETURN NEW;
	END IF;

	IF TG_TABLE_NAME = 'tasks' THEN
		IF EXISTS (
			SELECT 1
			FROM "task_note_links"
			WHERE "task_id" = OLD."id" AND "deleted_at" IS NULL
		) THEN
			RAISE EXCEPTION 'cannot move task while active task_note_links exist';
		END IF;
	ELSIF TG_TABLE_NAME = 'notes' THEN
		IF EXISTS (
			SELECT 1
			FROM "task_note_links"
			WHERE "note_id" = OLD."id" AND "deleted_at" IS NULL
		) THEN
			RAISE EXCEPTION 'cannot move note while active task_note_links exist';
		END IF;
	END IF;

	RETURN NEW;
END;
$$;
--> statement-breakpoint
CREATE TRIGGER "tasks_no_active_links_on_move_trigger"
BEFORE UPDATE OF "project_id" ON "tasks"
FOR EACH ROW
EXECUTE FUNCTION "enforce_no_active_links_on_move"();
--> statement-breakpoint
CREATE TRIGGER "notes_no_active_links_on_move_trigger"
BEFORE UPDATE OF "project_id" ON "notes"
FOR EACH ROW
EXECUTE FUNCTION "enforce_no_active_links_on_move"();
