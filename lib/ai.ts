import type {Project} from './data';
/** Interface para futura integração server-side. Somente dados públicos são permitidos. */
export type PublicInnovation=Pick<Project,'id'|'title'|'summary'|'category'|'modality'>;
export interface InnovationProvider { recommend(input:{category:string;projects:PublicInnovation[]}):Promise<string[]> }
export class LocalCategoryProvider implements InnovationProvider {
 async recommend({category,projects}:{category:string;projects:PublicInnovation[]}){return projects.filter(p=>!category||p.category===category).map(p=>p.id)}
}
