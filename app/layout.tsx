import type { Metadata } from 'next';
import './globals.css';
export const metadata: Metadata = { title:'InventGlobal | Innovation marketplace',description:'Conectando invenções, empresas e investidores.' };
export default function Layout({children}:{children:React.ReactNode}){return <html lang="pt-BR"><body>{children}</body></html>}
