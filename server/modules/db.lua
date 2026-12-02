local db = {}

function db.tryCreateDBTable()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `placed_props` (
            `id` INT(11) NOT NULL AUTO_INCREMENT,
            `type` TEXT NOT NULL COLLATE 'utf8mb3_general_ci',
            `model` TEXT NOT NULL COLLATE 'utf8mb3_general_ci',
            `pos_x` FLOAT NOT NULL DEFAULT '0',
            `pos_y` FLOAT NOT NULL DEFAULT '0',
            `pos_z` FLOAT NOT NULL DEFAULT '0',
            `rot_x` FLOAT NOT NULL DEFAULT '0',
            `rot_y` FLOAT NOT NULL DEFAULT '0',
            `rot_z` FLOAT NOT NULL DEFAULT '0',
            `creator` TEXT NOT NULL COLLATE 'utf8mb3_general_ci',
            `is_frozen` TINYINT(1) NULL DEFAULT '1',
            `bucket` INT NOT NULL DEFAULT 0,
            `create_date` TIMESTAMP NULL DEFAULT current_timestamp(),
            PRIMARY KEY (`id`) USING BTREE
        )
        COLLATE='utf8mb3_general_ci'
        ENGINE=InnoDB
        ;
    ]])
end

function db.ensureBucketColumn()
    MySQL.query.await([[
        ALTER TABLE `placed_props`
        ADD COLUMN IF NOT EXISTS `bucket` INT NOT NULL DEFAULT 0
    ]])
end

function db.saveProp(charId, model, propType, pos, rot, isFrozen, bucket)
    return MySQL.insert.await([[
        INSERT INTO `placed_props`
        (model, type, pos_x, pos_y, pos_z, rot_x, rot_y, rot_z, creator, is_frozen, bucket)
        VALUES
        (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ]], {
        model, propType, pos.x, pos.y, pos.z, rot.x, rot.y, rot.z, charId, isFrozen and 1 or 0, bucket
    })
end

function db.updateProp(id, pos, rot)
    MySQL.update.await([[
        UPDATE `placed_props`
        SET
            pos_x = ?,
            pos_y = ?,
            pos_z = ?,
            rot_x = ?,
            rot_y = ?,
            rot_z = ?
        WHERE `id` = ?
    ]], { pos.x, pos.y, pos.z, rot.x, rot.y, rot.z, id })
end

function db.deleteProp(id)
    MySQL.update.await('DELETE FROM `placed_props` WHERE `id` = ?', { id })
end

function db.fetchProps()
    return MySQL.query.await('SELECT * FROM `placed_props`') or {}
end

return db
