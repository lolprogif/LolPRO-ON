extends RefCounted
# Skill catalog. Server remains authoritative for level, mana and cooldown checks.
const SECRET_AGENT = [
	["Fire Aura",5],["Fireball",8],["Ice Impact",10],
	["Ice Spikes",12],["Lightning Cast",15],["Lightning Strike",20]
]
const CLASSES = {
	"Guerreiro":[["Corte devastador",5],["Espada giratória",8],["Investida",10],["Defesa de ferro",12],["Fúria",15],["Impacto sísmico",20]],
	"Ninja":[["Ataque duplo",5],["Camuflagem",8],["Lâmina venenosa",10],["Flecha perfurante",12],["Passo fantasma",15],["Nuvem tóxica",20]],
	"Shura":[["Chama sombria",5],["Lâmina arcana",8],["Explosão negra",10],["Escudo mágico",12],["Drenar energia",15],["Abismo",20]],
	"Xamã":[["Cura espiritual",5],["Raio sagrado",8],["Onda de água",10],["Tornado",12],["Terremoto",15],["Tempestade",20]],
	"Secret Agent":SECRET_AGENT
}
static func skills_for(character_class: String) -> Array:
	return CLASSES.get(character_class,CLASSES["Guerreiro"]).duplicate(true)
static func agent_skills() -> Array:
	return SECRET_AGENT.duplicate(true)
