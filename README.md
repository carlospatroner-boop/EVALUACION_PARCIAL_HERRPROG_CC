Base de datos para una empresa de repuestos automotrices, hecha en PostgreSQL. Guarda la información de clientes, empleados, proveedores, categorías, productos, compras, ventas y pagos.

Carlos José Carpio Mendoza

En la carpeta sql hay dos scripts. El primero, 01_tablas.sql, crea la base con sus tablas y al final muestra el diccionario de datos. El segundo, 02_reglas_negocio.sql, tiene la función, los triggers y el procedimiento, y después los datos de prueba y las pruebas.

En el primer script se ejecuta solo la línea que crea la base, luego hay que conectarse a bd_repuestos_automotrices y ejecutar el resto. En el segundo, las pruebas se ejecutan una por una y con autocommit activado, porque el procedimiento hace su propio commit o rollback.

En la carpeta diagramas están los ERD de DBeaver y pgAdmin, y en evidencias está el informe con las capturas.

Principales reglas de negocio:

Una compra se registra completa con el procedimiento, que recibe los productos en JSONB. Si un producto tiene un dato incorrecto no se guarda nada de la compra.

El stock aumenta solo cuando se agrega un producto a una compra completada. Si la compra está pendiente no cambia.

El total de la compra se actualiza solo cada vez que se agrega un detalle.

No se puede repetir una factura del mismo proveedor ni un producto dentro de la misma compra.

El stock no puede ser negativo, y los precios, costos y cantidades deben ser mayores que cero.

No se puede borrar un registro que ya se usa en otra tabla, por ejemplo un proveedor que tiene compras.
