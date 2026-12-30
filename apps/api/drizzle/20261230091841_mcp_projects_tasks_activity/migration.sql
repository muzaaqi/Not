ALTER TYPE "agent_activity_action" ADD VALUE 'create_project' BEFORE 'create_task';--> statement-breakpoint
ALTER TYPE "agent_activity_action" ADD VALUE 'update_project' BEFORE 'create_task';--> statement-breakpoint
ALTER TYPE "agent_activity_action" ADD VALUE 'delete_project' BEFORE 'create_task';--> statement-breakpoint
ALTER TYPE "agent_activity_action" ADD VALUE 'move_task' BEFORE 'create_note';--> statement-breakpoint
ALTER TYPE "agent_activity_action" ADD VALUE 'duplicate_task' BEFORE 'create_note';--> statement-breakpoint
ALTER TYPE "agent_activity_action" ADD VALUE 'reorder_tasks' BEFORE 'create_note';--> statement-breakpoint
ALTER TYPE "agent_activity_action" ADD VALUE 'delete_task' BEFORE 'create_note';--> statement-breakpoint
ALTER TYPE "agent_activity_entity" ADD VALUE 'project' BEFORE 'task';