extends RefCounted
# Skill catalog. Server remains authoritative for level, mana and cooldown checks.
const SECRET_AGENT = [
	["Fire Aura",1],["Fireball",1],["Ice Impact",1],
	["Ice Spikes",1],["Lightning Cast",1],["Lightning Strike",1]
]
const CLASSES = {
	"Guerreiro":[["Corte devastador",1],["Espada giratória",1],["Investida",1],["Defesa de ferro",1],["Fúria",1],["Impacto sísmico",1]],
	"Ninja":[["Ataque duplo",1],["Camuflagem",1],["Lâmina venenosa",1],["Flecha perfurante",1],["Passo fantasma",1],["Nuvem tóxica",1]],
	"Shura":[["Chama sombria",1],["Lâmina arcana",1],["Explosão negra",1],["Escudo mágico",1],["Drenar energia",1],["Abismo",1]],
	"Xamã":[["Cura espiritual",1],["Raio sagrado",1],["Onda de água",1],["Tornado",1],["Terremoto",1],["Tempestade",1]],
	"Secret Agent":SECRET_AGENT
}
static func skills_for(character_class: String) -> Array:
	return CLASSES.get(character_class,CLASSES["Guerreiro"]).duplicate(true)
static func agent_skills() -> Array:
	return SECRET_AGENT.duplicate(true)
