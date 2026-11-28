/* Configuración del sitio del taller. La clave es la «anon / publishable» de Supabase: es pública por diseño
   (las tablas están cerradas; solo responden las funciones nube_aportar y nube_totales). Nunca poner acá la
   service_role ni la secret. Sin URL o sin clave, la nube queda apagada y el resto funciona igual. */
window.TALLER = {
  supabaseUrl: '',
  supabaseKey: '',
  sala: 'osdepym-2026-12-02',
  sitio: 'https://emilianocobe.github.io/taller-adaptaris/'
};
