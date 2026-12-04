# Parches sobre open_oura

`oura-link/` es una copia de `crates/oura-link` de
[open_oura](https://github.com/Th0rgal/open_oura) en la revisión `4f7957d` (MIT,
ver `oura-link/LICENSE`), con dos cambios marcados con `PATCH` en el código:

1. **`transport.rs`: límite total por petición.** La espera solo terminaba tras
   un silencio, y cada notificación lo reiniciaba. Si el anillo no deja de enviar
   notificaciones, la petición no terminaba nunca. Ahora cada petición dura como
   máximo 20 ventanas de silencio (mínimo 30 s).
2. **`client.rs`: fin de la descarga.** La descarga paraba tras 3 lotes "pequeños"
   (menos de 32 eventos) con `bytes_left = 0`. Con el Ring 4 los lotes de la cola
   en vivo eran mayores, y la app se quedaba en "faltan 0 KB". Ahora, una vez que
   el anillo dijo `bytes_left = 0`, cualquier lote cuenta para ese límite de 3.

Cada arreglo tiene su prueba (`a_request_ends_even_if_the_ring_never_stops_talking`
y `drain_stops_on_a_large_tail_after_bytes_left_zero`):

```sh
cargo test --manifest-path rust/vendor/oura-link/Cargo.toml --no-default-features
```

Se aplican con `[patch]` en `rust/Cargo.toml`. Si se actualiza open_oura, revisar
si estos arreglos ya llegaron al proyecto original antes de quitar la copia.
