import { taskMutations } from './mutations'
import { taskQueries } from './queries'

export { POSITION_STEP, TaskNotFoundError, toTask } from './shared'

export const TasksService = {
	...taskQueries,
	...taskMutations,
}
