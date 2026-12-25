CREATE OR REPLACE FUNCTION "enforce_task_note_link_same_project"()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
	task_project_id uuid;
	note_project_id uuid;
BEGIN
	SELECT "project_id" INTO task_project_id
	FROM "tasks"
	WHERE "id" = NEW."task_id" AND "deleted_at" IS NULL
	FOR SHARE;

	SELECT "project_id" INTO note_project_id
	FROM "notes"
	WHERE "id" = NEW."note_id" AND "deleted_at" IS NULL
	FOR SHARE;

	IF task_project_id IS NULL OR note_project_id IS NULL THEN
		RAISE EXCEPTION 'task_note_links references missing or deleted task or note';
	END IF;

	IF NEW."project_id" IS DISTINCT FROM task_project_id OR NEW."project_id" IS DISTINCT FROM note_project_id THEN
		RAISE EXCEPTION 'task and note must belong to the same project as the link';
	END IF;

	RETURN NEW;
END;
$$;
