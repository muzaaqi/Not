export const queryKeys = {
	auth: {
		session: ['auth', 'session'] as const,
	},
	projects: {
		all: ['projects'] as const,
		list: (filters: { includeArchived: boolean }) => ['projects', 'list', filters] as const,
		detail: (projectId: string) => ['projects', 'detail', projectId] as const,
	},
	tasks: {
		all: ['tasks'] as const,
		active: ['tasks', 'active'] as const,
		byProject: (projectId: string) => ['tasks', 'project', projectId] as const,
		detail: (taskId: string) => ['tasks', 'detail', taskId] as const,
		notes: (taskId: string) => ['tasks', 'notes', taskId] as const,
	},
	notes: {
		all: ['notes'] as const,
		recent: ['notes', 'recent'] as const,
		byProject: (projectId: string) => ['notes', 'project', projectId] as const,
		detail: (noteId: string) => ['notes', 'detail', noteId] as const,
		revisions: (noteId: string) => ['notes', 'revisions', noteId] as const,
		revisionDetail: (noteId: string, revisionId: string) =>
			['notes', 'revisions', noteId, revisionId] as const,
		tasks: (noteId: string) => ['notes', 'tasks', noteId] as const,
	},
	search: {
		all: ['search'] as const,
		query: (term: string, type = 'all', projectId = 'all') =>
			['search', 'query', term, type, projectId] as const,
	},
	trash: {
		all: ['trash'] as const,
	},
	agentActivity: {
		all: ['agent-activity'] as const,
	},
	agentKeys: {
		all: ['agent-keys'] as const,
	},
} as const
